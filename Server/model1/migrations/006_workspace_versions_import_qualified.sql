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
INSERT INTO `justirl2_plenact_m1_stage`.`m1_schema_migrations` (migration_id,source_sha256,applied_at_utc,applied_by) VALUES ('006_workspace_versions','27994f4672c812d99c028f8e7fc662c180d7244e21bf65296a06d7ce4b82b955',UTC_TIMESTAMP(6),CURRENT_USER());
