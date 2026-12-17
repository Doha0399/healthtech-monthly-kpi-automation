# KPI Dictionary & Metric Governance

This document serves as the single source of truth for all metrics across the reporting mart and dashboards.

| KPI Name | Business Definition | Formula | Grain / Filter | Owner |
| :--- | :--- | :--- | :--- | :--- |
| **Total Orders** | Total placed orders during the reporting period | `COUNT(order_id)` | All statuses | Operations |
| **GMV (Gross Merchandise Value)** | Total gross value of all placed orders before discounts or cancellations | `SUM(gross_order_value)` | All statuses | Commercial |
| **Net Revenue** | Realized revenue from successfully delivered orders net of discounts | `SUM(gross_order_value - discount_amount)` | `order_status = 'delivered'` | Finance / Commercial |
| **Average Order Value (AOV)** | Average net spend per delivered order | `Net Revenue / Delivered Orders` | `order_status = 'delivered'` | Commercial |
| **Fulfillment Rate (%)** | Share of placed orders successfully delivered | `(Delivered Orders / Total Orders) × 100` | All statuses | Operations |
| **Cancellation Rate (%)** | Share of placed orders cancelled prior to delivery | `(Cancelled Orders / Total Orders) × 100` | All statuses | Operations |
| **On-Time Delivery Rate (OTD %)** | Share of delivered orders arriving at or below SLA target | `(On-Time Delivered / Delivered Orders) × 100` | `order_status = 'delivered'` | Logistics |
| **Median Delivery Time (mins)** | Typical delivery duration (resistant to extreme outliers) | `P50(delivered_at - order_created_at)` | `order_status = 'delivered'` | Logistics |
| **P90 Delivery Time (mins)** | Tail delivery latency (90% of orders arrive faster than this value) | `P90(delivered_at - order_created_at)` | `order_status = 'delivered'` | Logistics |
| **Repeat Order Share (%)** | Percentage of delivered orders placed by customers with at least one prior delivered order | `(Repeat Delivered Orders / Delivered Orders) × 100` | `order_status = 'delivered'` | Growth / CRM |
| **Cohort Retention Rate (M+N %)** | Percentage of a monthly cohort's customers placing ≥1 delivered order N months after their first delivered order | `(Active Cohort Customers at M+N / Cohort Size at M0) × 100` | Cohort based on first delivered order | Growth / CRM |
| **Unmapped SKU Rate (%)** | Share of orders containing at least one item missing standardized catalog mapping | `(Orders with has_unmapped_sku = TRUE / Total Orders) × 100` | All statuses | Data Quality |

## Key Governance Rules
1. **Cohort Assignment:** Customers are assigned to a cohort month strictly by their **first delivered order**, not signup date or cancelled attempts.
2. **Revenue Timing:** Revenue is recognized on `order_created_at` month for consistency with order volume; finance reconciliation exports may pivot on `delivered_at` where required.
3. **Division-by-Zero Protection:** All ratio queries enforce `NULLIF(denominator, 0)` to prevent pipeline failures on low-volume hub slices.
