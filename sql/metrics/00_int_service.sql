-- One row per accepted ticket opened by the observation cutoff.
-- closed:     resolved on or before the cutoff (a later resolution counts as still open)
-- eligible:   the deadline (opened_at plus the elapsed-hour target) is on or before the cutoff
-- breach:     eligible and either not closed or closed after the deadline
-- late_closed: closed after the deadline (whether or not the deadline is before the cutoff)

CREATE VIEW int_service_ticket_status AS
WITH dated AS (
    SELECT t.ticket_id, t.channel, t.priority, t.opened_at, t.resolved_at,
           datetime(t.opened_at, '+' || t.target_hours || ' hours') AS deadline,
           p.value AS cutoff
    FROM stg_service_tickets t
    JOIN layer_params p ON p.name = 'service_cutoff'
    WHERE t.opened_at <= p.value
), flagged AS (
    SELECT *, CASE WHEN resolved_at IS NOT NULL AND resolved_at <= cutoff THEN 1 ELSE 0 END AS closed
    FROM dated
)
SELECT ticket_id, channel, priority, opened_at, resolved_at, deadline, closed,
       CASE WHEN deadline <= cutoff THEN 1 ELSE 0 END AS eligible,
       CASE WHEN deadline <= cutoff AND (closed = 0 OR resolved_at > deadline) THEN 1 ELSE 0 END AS breach,
       CASE WHEN closed = 1 AND resolved_at > deadline THEN 1 ELSE 0 END AS late_closed
FROM flagged;
