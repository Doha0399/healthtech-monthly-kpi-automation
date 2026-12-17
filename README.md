# Automated E-Pharmacy Monthly KPI & Operational Analytics Framework

![SQL](https://img.shields.io/badge/SQL-PostgreSQL-336791?style=for-the-badge&logo=postgresql&logoColor=white)
![Looker Studio](https://img.shields.io/badge/Looker_Studio-4285F4?style=for-the-badge&logo=google&logoColor=white)
![Metabase](https://img.shields.io/badge/Metabase-509EE3?style=for-the-badge&logo=metabase&logoColor=white)
![Data Quality](https://img.shields.io/badge/Data_Quality-Automated_Checks-2EA44F?style=for-the-badge)

> **Data Confidentiality Notice:** All datasets, metrics, and case-study scenarios in this repository use **synthetic, anonymized data** modeled on typical health-tech and e-pharmacy fulfillment operations. No proprietary or client-identifiable information is included.

---

## 1. Executive Summary & Business Problem

Operations and leadership teams in fast-growing e-pharmacy platforms often struggle with fragmented reporting: spreadsheet exports arrive late, KPI definitions vary across departments (e.g., *GMV vs. Net Revenue*, *Gross vs. Delivered Orders*), and SLA breaches or chronic-refill drop-offs go unnoticed until month-end reviews.

This project designs an **end-to-end monthly KPI reporting framework** that replaces manual consolidation with:
- A normalized **Star Schema** (`fact_orders`, `dim_customers`, `dim_pharmacies`).
- Automated **Data Quality (DQ) guardrails** catching nulls, duplicate IDs, pricing anomalies, and unmapped SKUs before reporting.
- A reusable **SQL Analytics Mart** generating MoM growth, SLA compliance, cancellation root causes, and cohort retention.
- A **3-page Executive Dashboard blueprint** designed for Looker Studio and Metabase.

**Target Operational Impact (Modeled Benchmark):** Typically reduces recurring manual monthly reporting prep from ~12–15 hours to automated refresh cycles and establishes a single source of truth across Operations, Commercial, and Customer Support teams.

---

## 2. Analytics Architecture

```mermaid
flowchart LR
    A[Raw Transactional Tables<br/>& Product Catalog] --> B[SQL Staging &<br/>Data Quality Gate]
    B --> C[Core Star Schema<br/>fact_orders + dim_*]
    C --> D[KPI Analytics Marts<br/>Monthly KPIs • Cohorts • SLA]
    D --> E[Executive Dashboards<br/>Looker Studio / Metabase]
```

### Star Schema Overview
| Table | Granularity | Key Fields | Purpose |
| :--- | :--- | :--- | :--- |
| `fact_orders` | 1 row per order | `order_id`, `order_created_at`, `delivered_at`, `order_status`, `gross_order_value`, `discount_amount`, `has_unmapped_sku` | Core transactional events, SLA timestamps & financials |
| `dim_pharmacies` | 1 row per partner pharmacy | `pharmacy_id`, `region`, `pharmacy_tier`, `is_24h_partner` | Regional & partner-tier performance slicing |
| `dim_customers` | 1 row per customer | `customer_id`, `signup_date`, `acquisition_channel`, `has_chronic_profile` | Acquisition & chronic-refill segmentation |

---

## 3. KPI Hierarchy & Metrics Covered

Full formulas and edge-case rules are documented in [`docs/kpi_dictionary.md`](docs/kpi_dictionary.md).

- **Commercial & Growth:** GMV, Net Revenue (delivered after discounts), Average Order Value (AOV), MoM Net Revenue Growth %.
- **Fulfillment & SLA Health:** Fulfillment Rate %, Cancellation Rate % (by reason: `out_of_stock`, `insurance_rejected`, `customer_cancelled`, `delivery_delay`), On-Time Delivery (OTD) %, Median & P90 Delivery Time (mins).
- **Retention & Lifecycle:** Repeat Order Share %, Monthly Cohort Retention Matrix (`M0 → M11`), Chronic vs. Acute order behavior.
- **Data Governance:** Unmapped SKU Rate % (tracks catalog-matching health upstream).

---

## 4. SQL Analytics Layer

| File | Description | Key SQL Techniques |
| :--- | :--- | :--- |
| [`sql/01_schema_and_dq_checks.sql`](sql/01_schema_and_dq_checks.sql) | DDL schema definitions + 6 automated data quality assertions returning `PASS / WARN / FAIL` | Foreign keys, `CHECK` constraints, conditional `FILTER`, `UNION ALL` DQ suite |
| [`sql/02_monthly_kpi_mart.sql`](sql/02_monthly_kpi_mart.sql) | Executive monthly KPI rollup with MoM comparisons and cancellation shares | CTEs, `LAG()` window functions, `NULLIF` guards, `PERCENTILE_CONT(0.5)` |
| [`sql/03_cohort_and_sla_analysis.sql`](sql/03_cohort_and_sla_analysis.sql) | Cohort retention matrix, regional SLA breach ranking, and chronic vs. acute breakdown | `FIRST_VALUE()`, `DENSE_RANK()`, month-diff cohort logic, P90 latency |

*SQL Dialect:* PostgreSQL 14+ (easily adaptable to BigQuery or SQL Server).

---

## 5. Dashboard Design Blueprint (Looker Studio / Metabase)

1. **Page 1 — Executive Pulse:** Scorecards (Net Revenue, GMV, Fulfillment %, OTD %, AOV, MoM Δ) + 12-month trend line + Cancellation Reason stacked bar.
2. **Page 2 — Operations & SLA Root Cause:** Regional heatmap, Pharmacy Tier SLA breach table, P50 vs. P90 delivery time comparison, and Unmapped SKU trend monitor.
3. **Page 3 — Retention & Chronic Care:** Cohort retention heatmap (`M0–M6+`), acquisition channel quality comparison, and Chronic vs. Acute repeat behavior.

### Dashboard Previews

#### Page 1 — Executive Pulse
![Executive Pulse Dashboard](assets/01_executive_pulse.png)

#### Page 2 — Operations & SLA Root Cause
![Operations and SLA Dashboard](assets/02_operations_sla.png)

#### Page 3 — Retention & Chronic Care
![Retention and Chronic Care Dashboard](assets/03_retention_chronic.png)

---

## 6. How to Interpret & Act on the Metrics (Analytical Playbook)

To demonstrate decision-ready reporting (rather than passive charts), every monthly readout maps metric shifts to structured actions:

| Observed Signal (Illustrative Scenario) | Likely Root Cause | Recommended Business Action |
| :--- | :--- | :--- |
| **Rising `out_of_stock` cancellations** concentrated in Tier 2 regional hubs | Delayed inventory sync or high-demand SKU stockouts | Shift high-velocity chronic orders toward Tier 1 / 24h hubs and set reorder-point alerts |
| **P90 delivery time exceeds SLA** despite healthy median time | Long-tail outliers during peak evening shifts or insurance approval bottlenecks | Separate insurance pre-authorization wait time from courier transit time to isolate the true bottleneck |
| **Cohort retention dip between M1 and M2** on chronic profiles | Missed refill reminders or friction on repeat checkout | Launch automated Day-25 refill nudges targeting customers with `has_chronic_profile = TRUE` |
| **Unmapped SKU Rate > 2%** | New partner pharmacy catalogs uploaded with inconsistent naming | Trigger catalog fuzzy-matching & standardization review before month-end financial reporting |

---

## 7. Repository Structure

```text
healthtech-monthly-kpi-automation/
├── README.md
├── docs/
│   └── kpi_dictionary.md
├── sql/
│   ├── 01_schema_and_dq_checks.sql
│   ├── 02_monthly_kpi_mart.sql
│   └── 03_cohort_and_sla_analysis.sql
├── data/
│   ├── dim_pharmacies.csv
│   ├── dim_customers.csv
│   └── sample_orders_anonymized.csv
└── assets/
```

---

## 8. How to Run Locally / Reproduce
1. Execute `sql/01_schema_and_dq_checks.sql` in PostgreSQL (schema block) to create the tables.
2. Import the anonymized CSV files inside `data/` (load `dim_pharmacies` and `dim_customers` first, then `sample_orders_anonymized.csv` into `fact_orders`).
3. Run the DQ verification query at the bottom of `01_schema_and_dq_checks.sql` to verify `PASS` statuses.
4. Execute `02_monthly_kpi_mart.sql` and `03_cohort_and_sla_analysis.sql`, or connect the resulting views directly to **Metabase** or **Looker Studio**.

---

**Author:** Doha Almorsi — [GitHub](https://github.com/Doha0399) • [Email](mailto:doha.almorsi.alshaer@gmail.com)
