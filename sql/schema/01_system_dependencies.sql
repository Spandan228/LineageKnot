USE secops_threat_vault;
GO

IF NOT EXISTS (SELECT * FROM sys.schemas WHERE name = 'silver')
BEGIN
    EXEC('CREATE SCHEMA silver');
END
GO

IF OBJECT_ID('silver.dependency_healing_log', 'U') IS NOT NULL
BEGIN
    DROP TABLE silver.dependency_healing_log;
END
GO

IF OBJECT_ID('silver.system_dependencies', 'U') IS NOT NULL
BEGIN
    DROP TABLE silver.system_dependencies;
END
GO

CREATE TABLE silver.system_dependencies (
    dependency_id INT IDENTITY(1,1) PRIMARY KEY,
    source_node VARCHAR(100) NOT NULL,
    target_node VARCHAR(100) NULL,
    dependency_type VARCHAR(50) NOT NULL,
    dependency_status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
    dwh_load_date DATETIME2 DEFAULT GETDATE()
);

CREATE TABLE silver.dependency_healing_log (
    log_id INT IDENTITY(1,1) PRIMARY KEY,
    malicious_node VARCHAR(100) NOT NULL,
    broken_link_target VARCHAR(100) NOT NULL,
    healed_at DATETIME2 DEFAULT GETDATE(),
    confirmation_code VARCHAR(64) NOT NULL
);
GO
