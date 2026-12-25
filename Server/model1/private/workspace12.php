<?php
declare(strict_types=1);
namespace Plenact\PrivateData;

use PDO;
use function Plenact\PrivateAuth\authenticate;

require_once __DIR__.'/auth.php';
require_once __DIR__.'/data.php';
require_once __DIR__.'/validation.php';

// Private snapshot lane. Never insert aggregate documents in the 1.0 record feed.
final class Workspace12
{
    public function __construct(private PDO $db, private ValidationProcess $validator) {}

    private function owner(string $token, string $workspace): string
    {
        $identity = authenticate($this->db, $token);
        if (!$identity) throw new ApiFailure(401, 'unauthorized');
        if ($identity['workspace_id'] !== $workspace) throw new ApiFailure(404, 'not_found');
        return $identity['account_id'];
    }

    private function latest(string $workspace, string $epoch): ?array
    {
        $query = $this->db->prepare('SELECT revision, document, digest FROM m12_workspace_versions
            WHERE workspace_id=? AND epoch=? ORDER BY revision DESC LIMIT 1');
        $query->execute([$workspace, $epoch]);
        $row = $query->fetch(PDO::FETCH_ASSOC);
        if (!$row) return null;
        if (!hash_equals($row['digest'], hash('sha256', $row['document']))) {
            throw new ApiFailure(503, 'invalid_document');
        }
        return ['revision'=>(int)$row['revision'], 'document'=>$row['document']];
    }

    // Lock the same owner row for all writers. Recheck credentials after waiting.
    private function scoped(string $token, string $workspace, string $account, callable $action): array
    {
        $this->db->beginTransaction();
        try {
            $query = $this->db->prepare('SELECT epoch FROM m1_workspaces
                WHERE workspace_id=? AND owner_account_id=? FOR UPDATE');
            $query->execute([$workspace, $account]);
            $epoch = $query->fetchColumn();
            if (!$epoch || $this->owner($token, $workspace) !== $account) {
                throw new ApiFailure(404, 'not_found');
            }
            $result = $action($epoch);
            $this->db->commit();
            return $result;
        } catch (\Throwable $error) {
            if ($this->db->inTransaction()) $this->db->rollBack();
            throw $error;
        }
    }

    public function read(string $token, string $workspace): array
    {
        $account = $this->owner($token, $workspace);
        return $this->scoped($token, $workspace, $account, function ($epoch) use ($workspace) {
            return ['epoch'=>$epoch] + ($this->latest($workspace, $epoch) ?? ['revision'=>0, 'document'=>null]);
        });
    }

    public function save(string $token, string $workspace, string $epoch, int $base,
        string $operation, string $raw): array
    {
        $account = $this->owner($token, $workspace);
        if ($base < 0 || !uuidValid($operation) || !uuidValid($epoch)) throw new ApiFailure(422, 'invalid_request');
        $this->validator->workspace12($raw);
        $value = json_decode($raw, false, 128, JSON_THROW_ON_ERROR);
        if ($value->workspace_id !== $workspace ||
            $value->base_workspace->base_workspace->account->id !== $account) {
            throw new ApiFailure(422, 'identity_mismatch');
        }
        return $this->scoped($token, $workspace, $account, function ($current) use ($workspace, $epoch, $base, $operation, $raw) {
            if ($epoch !== $current) throw new ApiFailure(409, 'epoch_changed');
            $digest = hash('sha256', $raw);
            $query = $this->db->prepare('SELECT revision, digest, document FROM m12_workspace_versions
                WHERE workspace_id=? AND epoch=? AND operation_id=?');
            $query->execute([$workspace, $epoch, $operation]);
            $prior = $query->fetch(PDO::FETCH_ASSOC);
            if ($prior) {
                if (!hash_equals($prior['digest'], hash('sha256', $prior['document']))) {
                    throw new ApiFailure(503, 'invalid_document');
                }
                if ((int)$prior['revision'] !== $base + 1 || !hash_equals($prior['digest'], $digest)) {
                    throw new ApiFailure(409, 'operation_mismatch');
                }
                return ['epoch'=>$epoch, 'revision'=>$base + 1, 'replay'=>true];
            }
            $head = $this->latest($workspace, $epoch);
            if (($head['revision'] ?? 0) !== $base) throw new ApiFailure(409, 'revision_conflict');
            $insert = $this->db->prepare('INSERT INTO m12_workspace_versions
                (workspace_id,epoch,revision,operation_id,digest,document) VALUES (?,?,?,?,?,?)');
            $insert->execute([$workspace, $epoch, $base + 1, $operation, $digest, $raw]);
            return ['epoch'=>$epoch, 'revision'=>$base + 1, 'replay'=>false];
        });
    }
}
