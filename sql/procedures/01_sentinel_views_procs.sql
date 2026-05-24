USE secops_threat_vault;
GO

IF OBJECT_ID('silver.sp_self_heal_dependencies', 'P') IS NOT NULL
BEGIN
    DROP PROCEDURE silver.sp_self_heal_dependencies;
END
GO

IF OBJECT_ID('silver.v_dependency_sentinel', 'V') IS NOT NULL
BEGIN
    DROP VIEW silver.v_dependency_sentinel;
END
GO

CREATE VIEW silver.v_dependency_sentinel AS
WITH DependencyCTE AS (
    -- Anchor Member: Traverse starting from active root nodes
    SELECT 
        dependency_id,
        source_node,
        target_node,
        dependency_type,
        1 AS path_depth,
        CAST(source_node AS VARCHAR(MAX)) AS full_lineage_path,
        0 AS is_loop_detected
    FROM 
        silver.system_dependencies
    WHERE 
        target_node IS NULL
        AND dependency_status = 'ACTIVE'

    UNION ALL

    -- Recursive Member: Join child nodes if they are active
    SELECT 
        child.dependency_id,
        child.source_node,
        child.target_node,
        child.dependency_type,
        parent.path_depth + 1 AS path_depth,
        CAST(parent.full_lineage_path + ' -> ' + child.source_node AS VARCHAR(MAX)) AS full_lineage_path,
        CASE 
            WHEN CHARINDEX(' -> ' + child.source_node + ' -> ', ' -> ' + parent.full_lineage_path + ' -> ') > 0 THEN 1 
            ELSE 0 
        END AS is_loop_detected
    FROM 
        silver.system_dependencies child
    INNER JOIN 
        DependencyCTE parent ON child.target_node = parent.source_node
    WHERE 
        parent.is_loop_detected = 0
        AND parent.path_depth < 20
        AND child.dependency_status = 'ACTIVE'
)
SELECT 
    dependency_id,
    source_node,
    target_node,
    dependency_type,
    path_depth,
    full_lineage_path,
    is_loop_detected
FROM 
    DependencyCTE;
GO

-- Transaction-Safe Graph Self-Healing stored procedure
CREATE PROCEDURE silver.sp_self_heal_dependencies
AS
BEGIN
    SET NOCOUNT ON;
    SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;

    DECLARE @MaliciousNode VARCHAR(100);
    DECLARE @UpstreamNode VARCHAR(100);
    DECLARE @LineagePath VARCHAR(MAX);
    DECLARE @ConfirmationCode VARCHAR(64);

    BEGIN TRANSACTION;

    SELECT TOP 1 
        @MaliciousNode = source_node, 
        @UpstreamNode = target_node,
        @LineagePath = full_lineage_path
    FROM 
        silver.v_dependency_sentinel
    WHERE 
        is_loop_detected = 1;

    IF @MaliciousNode IS NOT NULL
    BEGIN
        SET @ConfirmationCode = CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', @MaliciousNode + '_healed_' + @UpstreamNode), 2);

        -- Mark the edge status as DEGRADED_HEALED to block loop traversal
        UPDATE silver.system_dependencies
        SET 
            dependency_status = 'DEGRADED_HEALED'
        WHERE 
            source_node = @MaliciousNode 
            AND target_node = @UpstreamNode;

        INSERT INTO silver.dependency_healing_log (malicious_node, broken_link_target, confirmation_code)
        VALUES (@MaliciousNode, @UpstreamNode, @ConfirmationCode);

        COMMIT TRANSACTION;

        SELECT 
            1 AS anomaly_found,
            @LineagePath AS loop_trace,
            @MaliciousNode AS malicious_node,
            @UpstreamNode AS upstream_node,
            'CONFIRMATION_CODE_SHA256_' + @ConfirmationCode AS confirmation_code;
    END
    ELSE
    BEGIN
        COMMIT TRANSACTION;
        SELECT 
            0 AS anomaly_found,
            NULL AS loop_trace,
            NULL AS malicious_node,
            NULL AS upstream_node,
            NULL AS confirmation_code;
    END
END;
GO
