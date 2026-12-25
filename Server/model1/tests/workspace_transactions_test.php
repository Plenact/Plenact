<?php
declare(strict_types=1);
require_once __DIR__.'/sqlite_test.php';
foreach (['auth','data','bootstrap','validation','transactions'] as $module) {
    require_once __DIR__."/../private/$module.php";
}
use function Plenact\PrivateAuth\uuid;
use Plenact\PrivateData\{ValidationProcess,Transactions,ReadService,ApiFailure};

function expectState(bool $ok, string $message): void {
    if (!$ok) throw new RuntimeException($message);
}

function databaseState(PDO $db): array {
    $rows = [];
    foreach (['workspaces','record_heads','record_revisions','changes','operation_receipts','transaction_receipts'] as $table) {
        $rows[$table] = $db->query("SELECT * FROM m1_$table ORDER BY rowid")->fetchAll(PDO::FETCH_ASSOC);
    }
    return $rows;
}

$db = new WorkspaceSQLite();
$db->exec(<<<'SQL'
CREATE TABLE m1_accounts(account_id PRIMARY KEY,account_status,created_at_utc);
CREATE TABLE m1_workspaces(workspace_id PRIMARY KEY,owner_account_id,epoch,change_sequence INTEGER,updated_at_utc);
CREATE TABLE m1_record_heads(workspace_id,record_id,record_type,epoch,revision INTEGER,change_sequence INTEGER,deleted INTEGER,document,asset_content,stored_at_utc,stored_by_account_id,PRIMARY KEY(workspace_id,record_id));
CREATE TABLE m1_record_revisions(workspace_id,epoch,record_id,record_type,revision INTEGER,change_sequence INTEGER,server_envelope,stored_at_utc,PRIMARY KEY(workspace_id,record_id,revision));
CREATE TABLE m1_changes(workspace_id,epoch,change_sequence INTEGER,record_id,revision INTEGER,stored_at_utc,PRIMARY KEY(workspace_id,epoch,change_sequence));
CREATE TABLE m1_operation_receipts(workspace_id,operation_id,transaction_id,epoch,record_id,record_type,revision,change_sequence,deleted,PRIMARY KEY(workspace_id,operation_id));
CREATE TABLE m1_transaction_receipts(workspace_id,transaction_id,epoch,request_sha256,receipt_sequence,receipt,stored_at_utc,PRIMARY KEY(workspace_id,transaction_id));
CREATE TABLE m1_asset_operations(workspace_id,operation_id);
SQL);
$f = json_decode(file_get_contents(__DIR__.'/write_integration_fixture.json'), false, 64, JSON_THROW_ON_ERROR);
$a = $f->account_id;
$w = $f->workspace_id;
$db->prepare("INSERT INTO m1_accounts VALUES (?, 'active', '2026-11-21 00:00:00')")->execute([$a]);
$db->prepare('INSERT INTO m1_workspaces VALUES (?,?,?,0,NULL)')->execute([$w,$a,$f->epoch]);
\Plenact\PrivateData\bootstrapWorkspace($db,$a);
$v = new ValidationProcess($argv[1] ?? 'python3', __DIR__.'/../validation/validator.py');
$engine = new Transactions($db,$v->request(...),$v->graph(...));
$reads = new ReadService($db);
$ops = [];
foreach ($f->records as $doc) {
    if (in_array($doc->record_type,['account','workspace'],true)) continue;
    $ops[] = ['operation_id'=>uuid(),'kind'=>'put','record_type'=>$doc->record_type,
              'record_id'=>$doc->id,'base_revision'=>null,'document'=>$doc];
    if ($doc->record_type === 'card') $card = $doc;
}
$request = ['protocol_version'=>'1.0','user_data_model_version'=>'1.0','workspace_id'=>$w,
            'epoch'=>$f->epoch,'device_id'=>uuid(),'transaction_id'=>uuid(),'operations'=>$ops];
$commit = fn(array $r) => $engine->commit($a,$w,$r['transaction_id'],json_encode($r,JSON_THROW_ON_ERROR));
$before = databaseState($db);
foreach (['record_revisions','transaction_receipts','operation_receipts','workspaces'] as $table) {
    $event = $table === 'workspaces' ? 'UPDATE' : 'INSERT';
    $db->exec("CREATE TRIGGER interrupt BEFORE $event ON m1_$table BEGIN SELECT RAISE(ABORT,'injected failure'); END");
    try {
        $commit($request);
        throw new LogicException("Missing fault at $table");
    } catch (PDOException $error) {
        if (!str_contains($error->getMessage(),'injected failure')) throw $error;
    }
    $db->exec('DROP TRIGGER interrupt');
    expectState(!$db->inTransaction() && databaseState($db) === $before,"Partial commit at $table");
}
$receipt = $commit($request);
$after = databaseState($db);
expectState(count($receipt['results']) === count($ops) && $commit($request) === $receipt
            && databaseState($db) === $after,'Lost receipt or duplicate write');
foreach ($ops as $op) {
    $stored = $reads->read($a,$w,$op['record_type'],$op['record_id']);
    expectState($stored['document'] == $op['document'], 'Document changed on read');
}
$edit = $request;
$edit['transaction_id'] = uuid();
$edit['operations'] = [['operation_id'=>uuid(),'kind'=>'put','record_type'=>'card','record_id'=>$card->id,
                        'base_revision'=>'1','document'=>$card]];
$stale = $edit;
$edit['operations'][0]['document'] = json_decode(json_encode($card, JSON_THROW_ON_ERROR));
$edit['operations'][0]['document']->payload->title = 'Edited on iOS';
$commit($edit);
$stale['device_id'] = uuid();
$stale['transaction_id'] = uuid();
$stale['operations'][0]['operation_id'] = uuid();
$winner = databaseState($db);
foreach (['conflict','idempotency_mismatch','epoch_mismatch','validation_failed'] as $reason) {
    $attempt = $stale;
    if ($reason === 'idempotency_mismatch') $attempt['transaction_id'] = $edit['transaction_id'];
    if ($reason === 'epoch_mismatch') $attempt['epoch'] = uuid();
    if ($reason === 'validation_failed') {
        $attempt['operations'][0]['base_revision'] = '2';
        $attempt['operations'][0]['document']->payload->list_id = uuid();
    }
    try {
        $commit($attempt);
        throw new LogicException("Expected $reason");
    } catch (ApiFailure $error) {
        expectState($error->errorCode === $reason, "Expected $reason got ".$error->errorCode);
    }
    expectState(databaseState($db) === $winner,'Rejected write changed database');
}
$read = $reads->read($a,$w,'card',$card->id);
expectState($read['revision'] === '2' && $read['document']->payload->title === 'Edited on iOS','Lost winning edit');
echo "PASS: Model 1.0 SQLite transactions, four rollback points, readback, replay, conflict, epoch and graph rejection.\n";
