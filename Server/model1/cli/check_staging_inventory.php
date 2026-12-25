<?php
declare(strict_types=1);
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }

// Frozen inventory for transitions through 006. Stream over SSH without deploying.
const STAGING_INVENTORY = [
    '001_core' => ['cb58318d79e2afe764400390012abf85bbd6bf34940e12da8556f75fed025fc8',
        ['m1_schema_migrations','m1_accounts','m1_workspaces','m1_record_heads','m1_record_revisions','m1_changes','m1_transaction_receipts','m1_operation_receipts']],
    '002_invite_auth' => ['cfd94e68ba8b7675386aa4e9507886d71d71749cb04ba7bfc79efb2f1eca0feb',
        ['m1_password_credentials','m1_private_sessions','m1_login_limits']],
    '003_snapshot_leases' => ['61acedc898e6d7e0b42413414552a48c9d5e6f53b31ff1ffcf186cb2fd831e86',
        ['m1_snapshot_leases','m1_snapshot_records']],
    '004_asset_transfer' => ['bdced641119b900fc91c4016ec400f3e03665ae091c62072912e02e454e6d26a',
        ['m1_asset_uploads','m1_asset_chunks','m1_asset_blobs','m1_asset_operations']],
    '005_lifecycle_jobs' => ['339df2a670804b97958e804aa4aab579d9fbdf59ac30024d0a8d423232889f92',
        ['m1_lifecycle_jobs','m1_lifecycle_blob_targets','m1_backup_artifacts']],
    '006_workspace_versions' => ['27994f4672c812d99c028f8e7fc662c180d7244e21bf65296a06d7ce4b82b955',
        ['m12_workspace_versions']],
];

/** Reject partial imports, unknown migrations, duplicate rows and storage drift. */
function stagingInventoryState(array $ledger, array $tables): string
{
    $expectedLedger = $expectedTables = [];
    foreach (STAGING_INVENTORY as $id => [$digest, $names]) {
        $expectedLedger[] = [$id, $digest];
        foreach ($names as $name) {
            $expectedTables[] = [$name, 'InnoDB', 'utf8mb4_unicode_ci'];
        }
        if (count($expectedLedger) >= 4) {
            sort($ledger);
            sort($tables);
            sort($expectedLedger);
            sort($expectedTables);
            if ($ledger === $expectedLedger && $tables === $expectedTables) {
                return match ($id) {
                    '004_asset_transfer' => '005 absent',
                    '005_lifecycle_jobs' => '005 recorded',
                    '006_workspace_versions' => '006 recorded',
                };
            }
        }
    }
    throw new RuntimeException('Unexpected inventory');
}


if (defined('PLENACT_INVENTORY_TEST')) { return; }
ini_set('display_errors', '0');
try {
    $config = json_decode(file_get_contents(getenv('HOME').'/plenact-private/model1-staging/config/database.json'),
        true, 512, JSON_THROW_ON_ERROR);
    $db = new PDO('mysql:host=localhost;dbname=justirl2_plenact_m1_stage;charset=utf8mb4',
        $config['username'], $config['password'], [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
    $db->exec('START TRANSACTION READ ONLY');
    $ledger = $db->query('SELECT migration_id, source_sha256 FROM m1_schema_migrations')->fetchAll(PDO::FETCH_NUM);
    $tables = $db->query("SELECT table_name, engine, table_collation FROM information_schema.tables
        WHERE table_schema = DATABASE() AND (LEFT(table_name, 3) = 'm1_' OR LEFT(table_name, 4) = 'm12_')")->fetchAll(PDO::FETCH_NUM);
    $db->exec('ROLLBACK');
    echo stagingInventoryState($ledger, $tables), ', ', count($ledger), ' matching migrations, ',
        count($tables), " matching tables. Backup and restore unverified.\n";
} catch (Throwable $error) {
    echo "STOP: staging unavailable or inventory mismatch. Do not import or retry.\n";
    exit(1);
}
