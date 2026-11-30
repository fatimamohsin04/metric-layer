-- SVC-03 open_backlog, in tickets. Grain: one row per channel.
-- Tickets opened by the cutoff and not resolved by the cutoff, due or not.
CREATE VIEW m_service_open_backlog AS
SELECT channel,
       SUM(CASE WHEN closed = 0 THEN 1 ELSE 0 END) AS numerator,
       NULL AS denominator,
       SUM(CASE WHEN closed = 0 THEN 1 ELSE 0 END) AS value
FROM int_service_ticket_status
GROUP BY channel
ORDER BY channel;
