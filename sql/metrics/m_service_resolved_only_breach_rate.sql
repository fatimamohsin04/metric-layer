-- SVC-02 resolved_only_breach_rate, in percent. Grain: one row per channel.
-- Kept only to show what a report hides when it looks at resolved tickets alone.
CREATE VIEW m_service_resolved_only_breach_rate AS
SELECT channel,
       SUM(late_closed) AS numerator,
       SUM(closed) AS denominator,
       ROUND(100.0 * SUM(late_closed) / NULLIF(SUM(closed), 0), 2) AS value
FROM int_service_ticket_status
GROUP BY channel
ORDER BY channel;
