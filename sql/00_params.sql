-- Parameters that belong to the metric definitions, not to the code.
-- Views read them from here, so a cutoff or a target is changed in one place.

CREATE TABLE layer_params (
    name  TEXT PRIMARY KEY,
    value TEXT NOT NULL,
    note  TEXT NOT NULL
);

INSERT INTO layer_params (name, value, note) VALUES
    ('service_cutoff', '2026-03-31 23:59:59',
     'Observation cutoff for service tickets, taken from the service-operations project.'),
    ('supplier_cutoff', '2026-03-31',
     'Observation cutoff for supplier orders and receipts, taken from the supplier-delivery project.'),
    ('supplier_grace_days', '2',
     'Grace period used only by the on-time-in-full rule version 2 (change C001).');

-- Elapsed-hour targets for the SLA metrics. They are scenario rules from the
-- service-operations project, not a company policy.
CREATE TABLE ref_sla_targets (
    priority     TEXT PRIMARY KEY,
    target_hours INTEGER NOT NULL
);

INSERT INTO ref_sla_targets (priority, target_hours) VALUES
    ('urgent', 24),
    ('standard', 48);
