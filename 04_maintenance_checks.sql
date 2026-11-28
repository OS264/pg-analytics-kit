-- 04_maintenance_checks.sql
-- Operational PostgreSQL diagnostics:
--   1. Unused indexes
--   2. Sequential-scan-heavy tables
--   3. Top slow queries via pg_stat_statements

-- --------------------------------------------------------
-- 1) Unused indexes
-- --------------------------------------------------------
-- Indexes that have not been used since the last checkpoint.
-- Note: pg_stat_user_indexes tracks index usage per database.
--   idx_scan = number of times the index was scanned (used)
--   idx_tup_read = number of tuple rows retrieved by index scans
--   idx_tup_fetch = number of tuple rows fetched by index scans
--
-- We look for indexes with idx_scan = 0 (never used) or very low usage.
-- Exclude system indexes and index names starting with 'pg_'.
SELECT
    schemaname,
    relname AS table_name,
    indexname,
    idx_scan,
    idx_tup_read,
    idx_tup_fetch,
    CASE
        WHEN idx_scan = 0 THEN 'Never used'
        WHEN idx_scan < 10 THEN 'Rarely used'
        ELSE 'Active'
    END AS usage_status,
    pg_size_pretty(pg_relation_size(indexrelid::regclass)) AS index_size
FROM pg_stat_user_indexes
WHERE idx_scan = 0
  AND schemaname NOT IN ('pg_catalog', 'information_schema')
  AND indexname NOT LIKE 'pg_%'
ORDER BY idx_scan ASC,
         pg_relation_size(indexrelid::regclass) DESC;