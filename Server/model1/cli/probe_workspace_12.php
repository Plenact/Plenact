<?php
declare(strict_types=1);
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }

// Only the pinned synthetic document, injected by the development runner.
$raw = base64_decode('__FIXTURE__', true);
if (!$raw || hash('sha256', $raw) !== '0e0a0d591739da57f80b23b83f39ec9ca508310358a29b08aba498381b1737eb') {
    exit(2);
}
ini_set('display_errors', '0');
try {
    $config = json_decode(file_get_contents(getenv('HOME').'/plenact-private/model1-staging/config/database.json'),
        true, 512, JSON_THROW_ON_ERROR);
    $db = new PDO('mysql:host=localhost;dbname=justirl2_plenact_m1_stage;charset=utf8mb4',
        $config['username'], $config['password'], [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
    $count = $db->query("SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=DATABASE()
        AND table_name IN ('m1_accounts','m1_workspaces','m1_record_heads') AND engine='InnoDB'");
    if ((int)$count->fetchColumn() !== 3) { throw new RuntimeException(); }
    $db->beginTransaction();
    try {
        $db->exec("SET @a=UUID(), @w=UUID(), @e=UUID(), @r=UUID()");
        $db->exec("INSERT INTO m1_accounts(account_id,account_status,created_at_utc,updated_at_utc)
            VALUES (@a,'active',UTC_TIMESTAMP(6),UTC_TIMESTAMP(6))");
        $db->exec("INSERT INTO m1_workspaces(workspace_id,owner_account_id,epoch,change_sequence,created_at_utc,updated_at_utc)
            VALUES (@w,@a,@e,1,UTC_TIMESTAMP(6),UTC_TIMESTAMP(6))");
        $insert = $db->prepare("INSERT INTO m1_record_heads(workspace_id,record_id,record_type,epoch,revision,
            change_sequence,deleted,document,stored_at_utc,stored_by_account_id)
            VALUES (@w,@r,'storage_probe',@e,1,1,0,?,UTC_TIMESTAMP(6),@a)");
        $insert->execute([$raw]);
        $where = " WHERE workspace_id=@w AND record_id=@r AND epoch=@e AND stored_by_account_id=@a";
        $read = "SELECT document FROM m1_record_heads".$where;
        $before = $db->query($read)->fetchColumn();
        $edit = $db->prepare("UPDATE m1_record_heads SET revision=2, change_sequence=2,
            document=JSON_REPLACE(document,'$.base_workspace.base_workspace.planning.content.cards[0].payload.title', ?)"
            .$where." AND revision=1");
        foreach (['Windows edit' => 1, 'Stale edit' => 0] as $title => $expected) {
            $edit->execute([$title]);
            if ($edit->rowCount() !== $expected) { throw new RuntimeException(); }
        }
        $after = $db->query($read.' AND revision=2')->fetchColumn();
    } finally {
        $db->rollBack();
    }
    $remaining = $db->query("SELECT (SELECT COUNT(*) FROM m1_accounts WHERE account_id=@a)
        + (SELECT COUNT(*) FROM m1_workspaces WHERE workspace_id=@w)
        + (SELECT COUNT(*) FROM m1_record_heads WHERE workspace_id=@w)")->fetchColumn();
    if ((int)$remaining !== 0 || !$before || !$after) { throw new RuntimeException(); }
    echo '[',$before,',',$after,']';
} catch (Throwable $failure) {
    fwrite(STDERR, "Staging probe failed at line ".$failure->getLine().". Check rollback before continuing.\n");
    exit(1);
}
