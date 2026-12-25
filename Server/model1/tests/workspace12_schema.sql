-- Local test schema only. Each committed version is also its immutable operation receipt.
CREATE TABLE m12_workspace_versions (
    workspace_id CHAR(36) NOT NULL,
    epoch CHAR(36) NOT NULL,
    revision BIGINT NOT NULL,
    operation_id CHAR(36) NOT NULL,
    digest CHAR(64) NOT NULL,
    document MEDIUMBLOB NOT NULL,
    PRIMARY KEY (workspace_id, epoch, revision),
    UNIQUE (workspace_id, epoch, operation_id),
    FOREIGN KEY (workspace_id) REFERENCES m1_workspaces(workspace_id)
);
