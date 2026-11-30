-- Staging for raw_service_tickets. Timestamps in the raw file look like 2026-03-01T09:30:00.
-- SQLite moves an impossible date such as 2026-02-30 to the next month instead of
-- failing, so a timestamp is valid only when it matches the pattern AND survives a
-- round trip through datetime() unchanged.
-- The first valid row for a ticket_id is kept; later rows with the same id are rejected.

CREATE VIEW stg_service_tickets_checked AS
WITH screened AS (
    SELECT t._row, t.ticket_id, t.opened_at, t.resolved_at, t.priority, t.channel,
           CASE
               WHEN TRIM(t.ticket_id) = '' THEN 'missing_key'
               WHEN NOT (t.opened_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]'
                         AND datetime(t.opened_at) = REPLACE(t.opened_at, 'T', ' ')) THEN 'invalid_timestamp'
               WHEN t.resolved_at <> ''
                    AND NOT (t.resolved_at GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]'
                             AND datetime(t.resolved_at) = REPLACE(t.resolved_at, 'T', ' ')) THEN 'invalid_timestamp'
               WHEN t.resolved_at <> '' AND t.resolved_at < t.opened_at THEN 'resolved_before_opened'
               WHEN t.channel NOT IN ('web', 'phone', 'email') THEN 'unknown_channel'
               WHEN t.priority NOT IN (SELECT priority FROM ref_sla_targets) THEN 'unknown_priority'
           END AS screen_reason
    FROM raw_service_tickets t
)
SELECT s._row, s.ticket_id, s.opened_at, s.resolved_at, s.priority, s.channel,
       CASE
           WHEN s.screen_reason IS NULL
                AND ROW_NUMBER() OVER (PARTITION BY s.ticket_id, s.screen_reason IS NULL ORDER BY s._row) > 1
               THEN 'duplicate_key'
           ELSE s.screen_reason
       END AS reject_reason
FROM screened s;

CREATE VIEW stg_service_tickets AS
SELECT c.ticket_id,
       REPLACE(c.opened_at, 'T', ' ') AS opened_at,
       CASE WHEN c.resolved_at = '' THEN NULL ELSE REPLACE(c.resolved_at, 'T', ' ') END AS resolved_at,
       c.priority,
       c.channel,
       r.target_hours
FROM stg_service_tickets_checked c
JOIN ref_sla_targets r ON r.priority = c.priority
WHERE c.reject_reason IS NULL;
