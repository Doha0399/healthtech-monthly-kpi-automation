-- ============================================================================
-- File: 02_monthly_kpi_mart.sql
-- Dialect: PostgreSQL 14+
-- Purpose: Executive Monthly KPI Mart with MoM growth, SLA metrics,
--          cancellation breakdown, and catalog mapping health.
-- ============================================================================

WITH enriched_orders AS (
    SELECT
        order_id,
        customer_id,
        DATE_TRUNC('month', order_created_at)::DATE AS report_month,
        order_created_at,
        order_status,
        cancellation_reason,
        gross_order_value,
        discount_amount,
        (gross_order_value - discount_amount) AS net_order_value,
        sla_target_minutes,
        has_unmapped_sku,
        CASE
            WHEN order_status = 'delivered'
            THEN (EXTRACT(EPOCH FROM (delivered_at - order_created_at)) / 60.0)::NUMERIC
        END AS delivery_minutes,
        MIN(CASE WHEN order_status = 'delivered' THEN order_created_at END)
            OVER (PARTITION BY customer_id) AS first_delivered_at
    FROM fact_orders
),
order_flags AS (
    SELECT
        *,
        CASE
            WHEN order_status = 'delivered' AND order_created_at > first_delivered_at
            THEN 1 ELSE 0
        END AS is_repeat_delivered_order,
        CASE
            WHEN order_status = 'delivered' AND delivery_minutes <= sla_target_minutes
            THEN 1 ELSE 0
        END AS is_on_time
    FROM enriched_orders
),
monthly_kpis AS (
    SELECT
        report_month,
        COUNT(*) AS total_orders,
        COUNT(*) FILTER (WHERE order_status = 'delivered') AS delivered_orders,
        COUNT(*) FILTER (WHERE order_status = 'cancelled') AS cancelled_orders,

        -- Financials
        ROUND(SUM(gross_order_value), 2) AS gmv,
        ROUND(COALESCE(SUM(net_order_value) FILTER (WHERE order_status = 'delivered'), 0), 2) AS net_revenue,
        ROUND(
            SUM(net_order_value) FILTER (WHERE order_status = 'delivered')
            / NULLIF(COUNT(*) FILTER (WHERE order_status = 'delivered'), 0),
            2
        ) AS aov,

        -- Fulfillment & SLA
        ROUND(100.0 * COUNT(*) FILTER (WHERE order_status = 'delivered') / NULLIF(COUNT(*), 0), 2) AS fulfillment_rate_pct,
        ROUND(100.0 * COUNT(*) FILTER (WHERE order_status = 'cancelled') / NULLIF(COUNT(*), 0), 2) AS cancellation_rate_pct,
        ROUND(
            100.0 * SUM(is_on_time)
            / NULLIF(COUNT(*) FILTER (WHERE order_status = 'delivered'), 0),
            2
        ) AS on_time_delivery_pct,
        ROUND(
            (PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY delivery_minutes))::NUMERIC,
            1
        ) AS median_delivery_mins,
        ROUND(
            (PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY delivery_minutes))::NUMERIC,
            1
        ) AS p90_delivery_mins,

        -- Cancellation Root-Cause Share (% of total orders)
        ROUND(100.0 * COUNT(*) FILTER (WHERE cancellation_reason = 'out_of_stock') / NULLIF(COUNT(*), 0), 2) AS cancel_oos_pct,
        ROUND(100.0 * COUNT(*) FILTER (WHERE cancellation_reason = 'insurance_rejected') / NULLIF(COUNT(*), 0), 2) AS cancel_insurance_pct,
        ROUND(100.0 * COUNT(*) FILTER (WHERE cancellation_reason = 'delivery_delay') / NULLIF(COUNT(*), 0), 2) AS cancel_delay_pct,
        ROUND(100.0 * COUNT(*) FILTER (WHERE cancellation_reason = 'customer_cancelled') / NULLIF(COUNT(*), 0), 2) AS cancel_customer_pct,

        -- Retention & Data Quality
        ROUND(
            100.0 * SUM(is_repeat_delivered_order)
            / NULLIF(COUNT(*) FILTER (WHERE order_status = 'delivered'), 0),
            2
        ) AS repeat_order_share_pct,
        ROUND(100.0 * COUNT(*) FILTER (WHERE has_unmapped_sku = TRUE) / NULLIF(COUNT(*), 0), 2) AS unmapped_sku_rate_pct
    FROM order_flags
    GROUP BY report_month
)
SELECT
    report_month,
    total_orders,
    delivered_orders,
    cancelled_orders,
    gmv,
    net_revenue,
    ROUND(
        100.0 * (net_revenue - LAG(net_revenue) OVER (ORDER BY report_month))
        / NULLIF(LAG(net_revenue) OVER (ORDER BY report_month), 0),
        2
    ) AS net_revenue_mom_pct,
    aov,
    fulfillment_rate_pct,
    cancellation_rate_pct,
    on_time_delivery_pct,
    median_delivery_mins,
    p90_delivery_mins,
    cancel_oos_pct,
    cancel_insurance_pct,
    cancel_delay_pct,
    cancel_customer_pct,
    repeat_order_share_pct,
    unmapped_sku_rate_pct
FROM monthly_kpis
ORDER BY report_month;
