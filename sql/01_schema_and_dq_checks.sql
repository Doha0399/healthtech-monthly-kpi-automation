-- ============================================================================
-- File: 01_schema_and_dq_checks.sql
-- Dialect: PostgreSQL 14+
-- Purpose: Star schema DDL + automated Data Quality (DQ) validation suite
-- ============================================================================

-- 1. Dimension: Partner Pharmacies
CREATE TABLE IF NOT EXISTS dim_pharmacies (
    pharmacy_id     VARCHAR(20) PRIMARY KEY,
    region          VARCHAR(50) NOT NULL,
    pharmacy_tier   VARCHAR(20) NOT NULL CHECK (pharmacy_tier IN ('Tier 1', 'Tier 2')),
    is_24h_partner  BOOLEAN NOT NULL DEFAULT FALSE
);

-- 2. Dimension: Customers (Anonymized IDs only)
CREATE TABLE IF NOT EXISTS dim_customers (
    customer_id          VARCHAR(20) PRIMARY KEY,
    signup_date          DATE NOT NULL,
    acquisition_channel  VARCHAR(40) NOT NULL CHECK (
                             acquisition_channel IN ('organic', 'paid_search', 'insurance_partner', 'referral')
                         ),
    has_chronic_profile  BOOLEAN NOT NULL DEFAULT FALSE
);

-- 3. Fact: Orders
CREATE TABLE IF NOT EXISTS fact_orders (
    order_id             VARCHAR(20) PRIMARY KEY,
    order_created_at     TIMESTAMP NOT NULL,
    delivered_at         TIMESTAMP NULL,
    customer_id          VARCHAR(20) NOT NULL REFERENCES dim_customers(customer_id),
    pharmacy_id          VARCHAR(20) NOT NULL REFERENCES dim_pharmacies(pharmacy_id),
    order_type           VARCHAR(20) NOT NULL CHECK (order_type IN ('chronic', 'acute', 'otc')),
    payment_type         VARCHAR(20) NOT NULL CHECK (payment_type IN ('insurance', 'cash', 'card')),
    order_status         VARCHAR(20) NOT NULL CHECK (order_status IN ('delivered', 'cancelled')),
    cancellation_reason  VARCHAR(40) NULL CHECK (
                             cancellation_reason IN ('out_of_stock', 'insurance_rejected', 'customer_cancelled', 'delivery_delay')
                         ),
    gross_order_value    NUMERIC(10, 2) NOT NULL CHECK (gross_order_value >= 0),
    discount_amount      NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (discount_amount >= 0),
    sla_target_minutes   INT NOT NULL CHECK (sla_target_minutes > 0),
    has_unmapped_sku     BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE INDEX IF NOT EXISTS idx_fact_orders_created_at ON fact_orders(order_created_at);
CREATE INDEX IF NOT EXISTS idx_fact_orders_customer_id ON fact_orders(customer_id);
CREATE INDEX IF NOT EXISTS idx_fact_orders_pharmacy_id ON fact_orders(pharmacy_id);

-- ============================================================================
-- Automated Data Quality (DQ) Checks Suite
-- Run after every ingestion batch before refreshing BI dashboards.
-- ============================================================================
WITH dq_checks AS (
    SELECT
        '1. Duplicate order_id' AS check_name,
        'CRITICAL' AS severity,
        COALESCE(SUM(dup_count - 1), 0) AS failed_records
    FROM (
        SELECT order_id, COUNT(*) AS dup_count
        FROM fact_orders
        GROUP BY order_id
        HAVING COUNT(*) > 1
    ) d

    UNION ALL

    SELECT
        '2. Invalid financials (gross <= 0 or discount > gross)' AS check_name,
        'CRITICAL' AS severity,
        COUNT(*) AS failed_records
    FROM fact_orders
    WHERE gross_order_value <= 0
       OR discount_amount < 0
       OR discount_amount > gross_order_value

    UNION ALL

    SELECT
        '3. Delivered order missing or invalid delivered_at' AS check_name,
        'CRITICAL' AS severity,
        COUNT(*) AS failed_records
    FROM fact_orders
    WHERE order_status = 'delivered'
      AND (delivered_at IS NULL OR delivered_at < order_created_at)

    UNION ALL

    SELECT
        '4. Status vs. cancellation_reason mismatch' AS check_name,
        'CRITICAL' AS severity,
        COUNT(*) AS failed_records
    FROM fact_orders
    WHERE (order_status = 'delivered' AND cancellation_reason IS NOT NULL)
       OR (order_status = 'cancelled' AND cancellation_reason IS NULL)

    UNION ALL

    SELECT
        '5. Unmapped SKU catalog warning' AS check_name,
        'WARNING' AS severity,
        COUNT(*) AS failed_records
    FROM fact_orders
    WHERE has_unmapped_sku = TRUE

    UNION ALL

    SELECT
        '6. Order timestamp prior to customer signup_date' AS check_name,
        'CRITICAL' AS severity,
        COUNT(*) AS failed_records
    FROM fact_orders f
    JOIN dim_customers c ON f.customer_id = c.customer_id
    WHERE f.order_created_at::DATE < c.signup_date
)
SELECT
    check_name,
    severity,
    failed_records,
    CASE
        WHEN failed_records = 0 THEN 'PASS'
        WHEN severity = 'WARNING' THEN 'WARN'
        ELSE 'FAIL'
    END AS status
FROM dq_checks
ORDER BY check_name;
