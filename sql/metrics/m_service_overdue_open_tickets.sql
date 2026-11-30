-- SVC-04 overdue_open_tickets, in tickets. Grain: one row per channel.
-- Open tickets whose deadline has already passed at the cutoff. These are the breaches
-- that a resolved-only report leaves out.
CREATE VIEW m_service_overdue_open_tickets AS
SELECT channel,
       SUM(CASE WHEN eligible = 1 AND closed = 0 THEN 1 ELSE 0 END) AS numerator,
       NULL AS denominator,
       SUM(CASE WHEN eligible = 1 AND closed = 0 THEN 1 ELSE 0 END) AS value
FROM int_service_ticket_status
GROUP BY channel
ORDER BY channel;
