<?php
declare(strict_types=1);

// The driver-specific class exposes createFunction from PHP 8.4 onward.
if (class_exists(\Pdo\Sqlite::class)) {
    class TestSQLite extends \Pdo\Sqlite {}
} else {
    class TestSQLite extends PDO {}
}

class WorkspaceSQLite extends TestSQLite {
    public function __construct() {
        parent::__construct('sqlite::memory:', null, null, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
        if (method_exists($this, 'createFunction')) {
            $this->createFunction('UNHEX', 'hex2bin', 1);
        } else {
            $this->sqliteCreateFunction('UNHEX', 'hex2bin', 1);
        }
    }

    // SQLite has no row locks. Multi-writer behavior is tested separately.
    public function prepare(string $query, array $options = []): PDOStatement|false {
        $sql = str_replace(' FOR UPDATE', '', $query);
        if (str_contains($sql, ' ON DUPLICATE KEY UPDATE ')) {
            $sql = str_replace(' ON DUPLICATE KEY UPDATE ', ' ON CONFLICT(workspace_id,record_id) DO UPDATE SET ', $sql);
            $sql = preg_replace('/VALUES\(([a-z_]+)\)/', 'excluded.$1', $sql);
        }
        return parent::prepare($sql, $options);
    }
}
