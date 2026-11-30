-- RET-02 net_sales, in halalas. Grain: one row per order month. See metrics/dictionary.csv.
-- Refunds are attributed to the month of the original order. The three columns after
-- value are shown for reading and for the reconciliation checks.
CREATE VIEW m_retail_net_sales AS
WITH monthly AS (
    SELECT order_month,
           SUM(sales_halala) AS sales_halala,
           SUM(refund_halala) AS refund_halala,
           SUM(net_halala) AS net_halala
    FROM int_retail_order_finance
    WHERE status = 'Delivered'
    GROUP BY order_month
)
SELECT order_month,
       net_halala AS numerator,
       NULL AS denominator,
       net_halala AS value,
       sales_halala,
       refund_halala,
       ROUND(100.0 * (net_halala - LAG(net_halala) OVER (ORDER BY order_month))
             / NULLIF(LAG(net_halala) OVER (ORDER BY order_month), 0), 2) AS net_change_pct
FROM monthly
ORDER BY order_month;
