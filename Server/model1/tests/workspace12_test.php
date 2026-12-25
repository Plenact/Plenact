<?php
declare(strict_types=1);
require_once __DIR__.'/../private/workspace12.php';
require_once __DIR__.'/sqlite_test.php';

use Plenact\PrivateData\{Workspace12, ValidationProcess, ApiFailure};
use function Plenact\PrivateAuth\uuid;

final class SnapshotSQLite extends TestSQLite
{
    public function prepare(string $query, array $options=[]): PDOStatement|false
    {
        return parent::prepare(str_replace([' FOR UPDATE','UTC_TIMESTAMP(6)','UNHEX(?)'],
            ['', 'CURRENT_TIMESTAMP', '?'], $query), $options);
    }
}

function verify(bool $ok): void
{
    if (!$ok) throw new RuntimeException('Unexpected snapshot state');
}

function rejected(string $code, callable $request): void
{
    try { $request(); } catch (ApiFailure $error) {
        if ($error->errorCode === $code) return;
        throw $error;
    }
    throw new RuntimeException('Unexpected acceptance: '.$code);
}

$root = dirname(__DIR__,3);
$validator = new ValidationProcess($argv[1], $root.'/Tools/UserDataModel/workspace_12.py');
$raw = file_get_contents($root.'/Doc/Strategy/Architecture/User-Data-Model/Contracts/1.2/Fixtures/complete-workspace.json');
$exchange = ($argv[2] ?? '') === '--exchange';
if ($exchange) $raw = trim(fgets(STDIN));
$value = json_decode($raw, false, 128, JSON_THROW_ON_ERROR);
$w = $value->workspace_id;
$a = $value->base_workspace->base_workspace->account->id;
$value->base_workspace->base_workspace->planning->content->cards[0]->payload->title = 'Desktop edit';
$edited = json_encode($value, JSON_THROW_ON_ERROR);
$epoch = uuid();
$op = uuid();
$token = bin2hex(random_bytes(32));
$second = bin2hex(random_bytes(32));
$file = tempnam(sys_get_temp_dir(), 'Plenact12');
if (!$file) throw new RuntimeException('Temporary database unavailable');
$open = static function () use ($file) {
    $db = new SnapshotSQLite('sqlite:'.$file);
    $db->exec('PRAGMA foreign_keys=ON');
    return $db;
};
try {
    $db = $open();
    $db->exec('CREATE TABLE m1_accounts(account_id PRIMARY KEY, account_status);
        CREATE TABLE m1_workspaces(workspace_id PRIMARY KEY, owner_account_id UNIQUE, epoch);
        CREATE TABLE m1_password_credentials(account_id PRIMARY KEY, credential_version);
        CREATE TABLE m1_private_sessions(token_sha256 PRIMARY KEY, account_id, credential_version, expires_at_utc, revoked_at_utc)');
    $db->exec(file_get_contents(__DIR__.'/workspace12_schema.sql'));
    $other = uuid();
    $foreign = uuid();
    foreach ([[$a,$w],[$other,$foreign]] as [$account,$workspace]) {
        $db->prepare("INSERT INTO m1_accounts VALUES (?,'active')")->execute([$account]);
        $db->prepare('INSERT INTO m1_workspaces VALUES (?,?,?)')->execute([$workspace,$account,$epoch]);
        $db->prepare('INSERT INTO m1_password_credentials VALUES (?,1)')->execute([$account]);
    }
    $third = bin2hex(random_bytes(32));
    foreach ([$token,$second,$third] as $key) {
        $db->prepare("INSERT INTO m1_private_sessions VALUES (?,?,1,'2099-01-01',NULL)")
            ->execute([hash('sha256',$key),$key===$third ? $other : $a]);
    }
    $service = new Workspace12($db, $validator);
    verify($service->read($token,$w)['revision'] === 0);
    rejected('unauthorized', fn()=> $service->read('', $w));
    rejected('not_found', fn()=> $service->read($third,$w));
    rejected('identity_mismatch', fn()=> $service->save($third,$foreign,$epoch,0,uuid(),$raw));
    rejected('validation_failed', fn()=> $service->save($token,$w,$epoch,0,uuid(),'{"workspace_id":"wrong",'.substr(ltrim($raw),1)));
    rejected('payload_too_large', fn()=> $service->save($token,$w,$epoch,0,uuid(),str_repeat(' ',8388609)));
    verify($service->save($token,$w,$epoch,0,$op,$raw)['revision'] === 1);
    unset($service,$db);
    $db = $open();
    $service = new Workspace12($db,$validator);
    $loaded = $service->read($second,$w)['document'];
    verify($loaded === $raw);
    if ($exchange) {
        echo $loaded,"\n";
        fflush(STDOUT);
        $intent = json_decode(fgets(STDIN), true, 8, JSON_THROW_ON_ERROR);
        $incoming = json_decode($loaded, false, 128, JSON_THROW_ON_ERROR);
        $cards = $incoming->base_workspace->base_workspace->planning->content->cards;
        $matches = array_filter($cards, fn($card) => $card->id === $intent['card_id']);
        verify(count($matches) === 1 && $intent['title'] === 'Desktop edit');
        $target = reset($matches);
        verify(!$target->payload->editing_locked && !$target->payload->archived);
        $target->payload->title = $intent['title'];
        $edited = json_encode($incoming, JSON_THROW_ON_ERROR);
    }
    verify($service->save($second,$w,$epoch,0,$op,$raw)['replay']);
    rejected('operation_mismatch', fn()=> $service->save($second,$w,$epoch,0,$op,$edited));
    rejected('epoch_changed', fn()=> $service->save($second,$w,uuid(),1,uuid(),$edited));
    $db->exec("CREATE TRIGGER interrupt AFTER INSERT ON m12_workspace_versions BEGIN SELECT RAISE(ABORT,'interrupt'); END");
    $editId = uuid();
    try {
        $service->save($second,$w,$epoch,1,$editId,$edited);
        throw new RuntimeException('Interrupt failed');
    } catch (PDOException $e) { verify(str_contains($e->getMessage(),'interrupt')); }
    verify(!$db->inTransaction() && $service->read($token,$w)['document'] === $raw);
    $db->exec('DROP TRIGGER interrupt');
    verify($service->save($second,$w,$epoch,1,$editId,$edited)['revision'] === 2);
    rejected('revision_conflict', fn()=> $service->save($token,$w,$epoch,1,uuid(),$raw));
    verify($service->save($token,$w,$epoch,0,$op,$raw)['revision'] === 1);
    unset($service,$db);
    $db = $open();
    $service = new Workspace12($db,$validator);
    $returned = $service->read($token,$w)['document'];
    verify($returned === $edited);
    if ($exchange) echo $returned,"\n";
    verify((int)$db->query('SELECT COUNT(*) FROM m12_workspace_versions')->fetchColumn() === 2);
    $db->exec("UPDATE m12_workspace_versions SET document='broken' WHERE revision=2");
    rejected('invalid_document', fn()=> $service->read($second,$w));
    rejected('invalid_document', fn()=> $service->save($second,$w,$epoch,1,$editId,$edited));
    $db->exec("UPDATE m1_private_sessions SET expires_at_utc='2000-01-01'");
    rejected('unauthorized', fn()=> $service->save($token,$w,$epoch,2,uuid(),$edited));
    $db->exec("UPDATE m1_private_sessions SET expires_at_utc='2099-01-01', revoked_at_utc=CURRENT_TIMESTAMP");
    rejected('unauthorized', fn()=> $service->read($token,$w));
    echo "PASS: verified private 1.2 saves, reopen, session isolation, retry, rollback and conflicts.\n";
} finally {
    unset($service,$db);
    unlink($file);
}
