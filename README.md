# theLook eCommerce — Analytics Engineering Flagship Project

End-to-end **Analytics Engineering** portfolio project built with **dbt Core + DuckDB** (`$0` local stack), progressing from foundational **Kimball Star Schema & CoNVO scoping** through **Incremental/SCD2/Governance**, **Slim CI & Performance Tuning**, and **Semantic Layer / AI Context**.

---

## Tech Stack
* **Transformation & Testing:** `dbt-core` (`1.12.7`), `dbt-duckdb` (`1.11.1`)
* **Local Analytical Warehouse:** `DuckDB` (`2.0.1`)
* **SQL Linting:** `sqlfluff` (`4.5.0`, dbt templater + DuckDB dialect)
* **Ingestion:** Python `3.12` (`scripts/load_raw_thelook.py`)

---

## Project Progress

| Stage | Sprint | Scope | Status |
| :--- | :--- | :--- | :---: |
| **Stage 1** | **Sprint 1A (Part 1)** | CoNVO, Data Profiling, Star Schema ERD & Defensive Staging (`5` raw tables, `38` dbt tests, `sqlfluff` 0 errors) | ✅ Done |
| **Stage 1** | **Sprint 1A (Part 2)** | `intermediate/` (`1-N` → `1-1`), `marts/` (`fct_order_items`, `fct_order_fulfillment`, Role-Playing `dim_date`, `dim_users`, `dim_products`), `2` Singular Reconciliation Tests | 🔄 In Progress |
| **Stage 1** | **Sprint 1B** | `events` Factless Fact, `inventory_items` Periodic Snapshot Fact, Junk/Mini-Dimension | ⏳ Planned |
| **Stage 2** | — | Multi-day Incremental (`Day 1 → 2 → 3`), Late-Arriving Facts/Dims, SCD Type 2 (`dbt snapshot`), Contracts, Unit Tests, GitHub Actions PR CI | ⏳ Planned |
| **Stage 3** | — | `EXPLAIN ANALYZE` Tuning, Pipeline Reliability, Iceberg/WAP Concepts, Slim CI (`--defer --state`), ADRs | ⏳ Planned |
| **Stage 4** | — | Business Metrics (AARRR/CLV), Semantic Layer (`MetricFlow`), dbt Mesh & AI Context | ⏳ Planned |

---

## Repository Structure
* `docs/stage1a_convo_and_erd.md` — CoNVO business scoping, verified DuckDB profiling summary, Star Schema ERD, and grain specifications.
* `scripts/load_raw_thelook.py` — Loads raw `theLook eCommerce` CSVs into `warehouse.duckdb` (`raw` schema).
* `dbt/models/staging/` — `1-1` cleaned views (`stg_orders`, `stg_order_items`, `stg_users`, `stg_products`, `stg_distribution_centers`) with UTC normalization and `38` schema/relationship tests.
* `dbt/models/intermediate/` — Pre-aggregation & `1-N` → `1-1` fan-out prevention layer *(in progress)*.
* `dbt/models/marts/` — Kimball Facts & Conformed Dimensions *(in progress)*.
