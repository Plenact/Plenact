CREATE TABLE `justirl2_plenact_m1_stage`.`m12_workspace_versions` (
    workspace_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    epoch CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    revision BIGINT NOT NULL,
    operation_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    digest CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    document MEDIUMBLOB NOT NULL,
    stored_at_utc DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (workspace_id, epoch, revision),
    UNIQUE KEY m12_operation (workspace_id, epoch, operation_id),
    CONSTRAINT m12_workspace_fk FOREIGN KEY (workspace_id) REFERENCES `justirl2_plenact_m1_stage`.`m1_workspaces`(workspace_id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
