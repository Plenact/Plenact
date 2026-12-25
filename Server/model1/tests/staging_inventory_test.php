<?php
declare(strict_types=1);
define('PLENACT_INVENTORY_TEST', true);
require __DIR__.'/../cli/check_staging_inventory.php';

function verifyInventory(array $ledger, array $tables, string $expected = 'blocked'): void
{
    try {
        $actual = stagingInventoryState($ledger, $tables);
    } catch (RuntimeException $e) {
        $actual = 'blocked';
    }
    if ($actual !== $expected) { throw new RuntimeException("Expected $expected, received $actual"); }
}


$ledger = $tables = [];
$dir = __DIR__.'/../migrations/';
foreach (STAGING_INVENTORY as $id => [$digest, $names]) {
    $sql = file_get_contents($dir.$id.'.sql');
    preg_match_all('/CREATE TABLE `justirl2_plenact_m1_stage`\.`(m1_\w+)`/', $sql, $matches);
    if (hash('sha256', $sql) !== $digest || $matches[1] !== $names) {
        throw new RuntimeException("Inventory drift in $id");
    }
    if ($id === '005_lifecycle_jobs') {
        $history = json_decode(file_get_contents($dir.'applied-staging.json'), true, 512, JSON_THROW_ON_ERROR);
        $observed = [];
        foreach ($history['migrations'] as $record) {
            $observed[] = [$record['id'], $record['source_sha256']];
        }
        if (count($observed) === 5 && end($observed) === [$id, $digest]) {
            array_pop($observed);
        }
        if ($ledger !== $observed || count($tables) !== 17) {
            throw new RuntimeException('Inventory diverges from staging history');
        }
        verifyInventory($observed, $tables, '005 absent');
        verifyInventory(array_merge($ledger, [[$id, $digest]]), $tables);
    }
    foreach ($names as $name) {
        $tables[] = [$name, 'InnoDB', 'utf8mb4_unicode_ci'];
        verifyInventory($ledger, $tables);
    }
    $ledger[] = [$id, $digest];
}
if (count($tables) !== 20 || count($ledger) !== 5) { throw new RuntimeException('Incomplete inventory'); }
verifyInventory(array_reverse($ledger), array_reverse($tables), '005 recorded');
verifyInventory(array_merge($ledger, [$ledger[0]]), $tables);
verifyInventory($ledger, array_slice($tables, 1));
verifyInventory($ledger, array_merge($tables, [['m1_extra', 'InnoDB', 'utf8mb4_unicode_ci']]));
foreach ([1 => 'MyISAM', 2 => 'utf8_general_ci'] as $index => $wrong) {
    $modified = $tables;
    $modified[0][$index] = $wrong;
    verifyInventory($ledger, $modified);
}
$ledger[0][1] = str_repeat('0', 64);
verifyInventory($ledger, $tables);
echo "Verified frozen sources, pre/post inventories, partial imports and drift.\n";
