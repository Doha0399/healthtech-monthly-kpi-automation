-- ============================================================================
-- File: 03_cohort_and_sla_analysis.sql
-- Dialect: PostgreSQL 14+
-- Purpose: Deep-dive analyses supporting executive decision-making:
--          (1) Monthly Cohort Retention Matrix
--          (2) Regional & Pharmacy Tier SLA Breach Ranking
--          (3) Chronic vs. Acute Order Economics & Quality
-- ============================================================================

-- 1. MONTHLY COHORT RETENTION MATRIX (Based on first delivered order)
WITH delivered_orders AS (
    SELECT
        customer_id,
        DATE_TRUNC('month', order_created_at)::DATE AS order_month
    FROM fact_orders
    WHERE order_status = 'delivered'
),
customer_cohorts AS (
    SELECT
        customer_id,
        MIN(order_month) AS cohort_month
    FROM delivered_orders
    GROUP BY customer_id
),
cohort_activity AS (
    SELECT
        c.cohort_month,
        (
            (EXTRACT(YEAR FROM d.order_month) - EXTRACT(YEAR FROM c.cohort_month)) * 12
            + (EXTRACT(MONTH FROM d.order_month) - EXTRACT(MONTH FROM c.cohort_month))
        )::INT AS months_since_first_order,
        COUNT(DISTINCT d.customer_id) AS active_customers
    FROM delivered_orders d
    JOIN customer_cohorts c ON d.customer_id = c.customer_id
    GROUP BY c.cohort_month, months_since_first_order
)
SELECT
    cohort_month,
    months_since_first_order,
    active_customers,
    FIRST_VALUE(active_customers) OVER (
        PARTITION BY cohort_month
        ORDER BY months_since_first_order
    ) AS cohort_size,
    ROUND(
        100.0 * active_customers
        / NULLIF(
            FIRST_VALUE(active_customers) OVER (
                PARTITION BY cohort_month
                ORDER BY months_since_first_order
            ),
            0
        ),
        1
    ) AS retention_rate_pct
FROM cohort_activity
ORDER BY cohort_month, months_since_first_order;


-- 2. REGIONAL & PHARMACY TIER SLA BREACH RANKING
WITH ops_enriched AS (
    SELECT
        p.region,
        p.pharmacy_tier,
        f.order_status,
        f.cancellation_reason,
        f.sla_target_minutes,
        CASE
            WHEN f.order_status = 'delivered'
            THEN (EXTRACT(EPOCH FROM (f.delivered_at - f.order_created_at)) / 60.0)::NUMERIC
        END AS delivery_minutes
    FROM fact_orders f
    JOIN dim_pharmacies p ON f.pharmacy_id = p.pharmacy_id
),
grouped_ops AS (
    SELECT
        region,
        pharmacy_tier,
        COUNT(*) AS total_orders,
        COUNT(*) FILTER (WHERE order_status = 'delivered') AS delivered_orders,
        COUNT(*) FILTER (WHERE order_status = 'cancelled' AND cancellation_reason = 'out_of_stock') AS oos_cancellations,
        COUNT(*) FILTER (WHERE order_status = 'delivered' AND delivery_minutes > sla_target_minutes) AS sla_breaches,
        ROUND(
            100.0 * COUNT(*) FILTER (WHERE order_status = 'delivered' AND delivery_minutes > sla_target_minutes)
            / NULLIF(COUNT(*) FILTER (WHERE order_status = 'delivered'), 0),
            2
        ) AS sla_breach_rate_pct,
        ROUND(
            (PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY delivery_minutes))::NUMERIC,
            1
        ) AS median_delivery_mins,
        ROUND(
            (PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY delivery_minutes))::NUMERIC,
            1
        ) AS p90_delivery_mins
    FROM ops_enriched
    GROUP BY region, pharmacy_tier
)
SELECT
    DENSE_RANK() OVER (ORDER BY sla_breach_rate_pct DESC NULLS LAST) AS breach_priority_rank,
    region,
    pharmacy_tier,
    total_orders,
    delivered_orders,
    oos_cancellations,
    sla_breaches,
    sla_breach_rate_pct,
    median_delivery_mins,
    p90_delivery_mins
FROM grouped_ops
ORDER BY breach_priority_rank, total_orders DESC;


-- 3. CHRONIC VS. ACUTE VS. OTC ORDER ECONOMICS
SELECT
    f.order_type,
    COUNT(*) AS total_orders,
    ROUND(100.0 * COUNT(*) FILTER (WHERE f.order_status = 'delivered') / NULLIF(COUNT(*), 0), 2) AS fulfillment_rate_pct,
    ROUND(
        SUM(f.gross_order_value - f.discount_amount) FILTER (WHERE f.order_status = 'delivered')
        / NULLIF(COUNT(*) FILTER (WHERE f.order_status = 'delivered'), 0),
        2
    ) AS avg_net_order_value,
    ROUND(100.0 * COUNT(*) FILTER (WHERE f.has_unmapped_sku = TRUE) / NULLIF(COUNT(*), 0), 2) AS unmapped_sku_rate_pct,
    ROUND(100.0 * COUNT(*) FILTER (WHERE f.payment_type = 'insurance') / NULLIF(COUNT(*), 0), 2) AS insurance_share_pct
FROM fact_orders f
GROUP BY f.order_type
ORDER BY total_orders DESC;
