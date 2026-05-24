USE secops_threat_vault;
GO

INSERT INTO silver.system_dependencies (source_node, target_node, dependency_type)
VALUES
    ('PortalService', NULL, 'REST'),
    ('AuthService', 'PortalService', 'gRPC'),
    ('PaymentService', 'AuthService', 'gRPC'),
    ('NotificationService', 'PaymentService', 'MessageQueue'),
    ('ServiceA', 'PortalService', 'REST'),
    ('ServiceA', 'ServiceB', 'gRPC'),
    ('ServiceB', 'ServiceC', 'REST'),
    ('ServiceC', 'ServiceA', 'MessageQueue');
GO
