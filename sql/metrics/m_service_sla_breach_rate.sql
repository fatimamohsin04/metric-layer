-- SVC-01 sla_breach_rate, in percent. Grain: one row per channel.
-- Denominator: tickets whose deadline has passed at the cutoff. An unresolved ticket
-- past its deadline is a breach.
CREATE VIEW m_service_sla_breach_rate AS
SELECT channel,
       SUM(breach) AS numerator,
       SUM(eligible) AS denominator,
       ROUND(100.0 * SUM(breach) / NULLIF(SUM(eligible), 0), 2) AS value
FROM int_service_ticket_status
GROUP BY channel
ORDER BY channel;
