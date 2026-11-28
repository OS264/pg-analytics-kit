# pg-analytics-kit

A collection of SQL scripts for PostgreSQL analytics, covering schema design, cohort retention analysis, funnel conversion metrics, and operational maintenance diagnostics.

## Files Overview

| File | Description |
|------|-------------|
| `01_schema.sql` | Multi-tenant SaaS schema with `tenants`, `subscriptions`, range-partitioned `events`, and `audit_log` tables. Includes primary/foreign keys, check constraints, composite indexes, and GIST/GIN indexes for JSONB and text search. |
| `02_retention_cohorts.sql` | Monthly user cohort retention query using CTEs, `DATE_TRUNC`, `MIN(...) OVER (...)` for cohort assignment, and percentage retention calculations. Outputs point-in-time and cumulative retention by cohort month. |
| `03_funnel_and_rolling.sql` | Multi-step conversion funnel counts (signup → profile_setup → invite_friend → first_purchase) with conversion percentages. Also computes rolling 7-day and 30-day active user metrics using window frames (`RANGE BETWEEN INTERVAL '6 days' PRECEDING AND CURRENT ROW`). |
| `04_maintenance_checks.sql` | Operational PostgreSQL diagnostics: unused indexes (idx_scan = 0), tables with heavy sequential scans, and top slow queries via `pg_stat_statements`. |

## Assumptions

- All scripts operate on a PostgreSQL database (v12+ recommended).
- The `events` table uses the range-partitioned schema from `01_schema.sql`.
- Event names in `03_funnel_and_rolling.sql` match the default set (`signup`, `profile_setup`, `invite_friend`, `first_purchase`). Adjust the `IN (...)` clause if your event names differ.
- `pg_stat_statements` is enabled in the target database for the maintenance checks.

## How to Run

All scripts are designed to be run via `psql`. Example:

```bash
# 1. Create a database and enable extensions
createdb my_analytics_db
psql -d my_analytics_db -c "CREATE EXTENSION IF NOT EXISTS pg_trgm;"

# 2. Load the schema
psql -d my_analytics_db -f 01_schema.sql

# 3. Load retention cohort query
psql -d my_analytics_db -f 02_retention_cohorts.sql

# 4. Load funnel and rolling metrics
psql -d my_analytics_db -f 03_funnel_and_rolling.sql

# 5. Run maintenance diagnostics
psql -d my_analytics_db -f 04_maintenance_checks.sql
```

To run with `ON_ERROR_STOP`:

```bash
psql --set ON_ERROR_STOP=1 -v ON_ERROR_STOP=1 -d my_analytics_db -f 01_schema.sql
```

## Requirements

- PostgreSQL 12 or later
- `pg_trgm` extension (for text similarity; created automatically by `01_schema.sql`)
- `pg_stat_statements` extension (for maintenance checks; enable with `CREATE EXTENSION IF NOT EXISTS pg_stat_statements;`)

## License

MIT