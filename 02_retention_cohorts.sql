-- 02_retention_cohorts.sql
-- Monthly user cohort retention query
-- Uses CTEs, DATE_TRUNC for cohort assignment,
-- and MIN() OVER () to determine first event per user.
-- Calculates percentage retention per cohort month.

-- --------------------------------------------------------
-- Assumptions:
--   - The `events` table from 01_schema.sql is populated
--   - Each row represents a user action (e.g. 'sign_up', 'purchase')
--   - A user's "cohort month" is the month of their first event
-- --------------------------------------------------------

WITH
  -- Step 1: Assign each user to a cohort based on their first event month
  user_events AS (
    SELECT
        user_id,
        DATE_TRUNC('month', created_at) AS event_month,
        event_name
    FROM events
    WHERE user_id IS NOT NULL
),

  cohort_assignment AS (
    SELECT
        user_id,
        event_month AS cohort_month,
        -- The cohort month is the minimum (earliest) event month per user
        MIN(event_month) OVER (PARTITION BY user_id) AS first_month
    FROM user_events
    GROUP BY user_id, event_month
),

  -- Step 2: Determine which cohort months each user "survives" to
 -- A user is considered retained in a given month if they have an event
 -- in that month or later, relative to their cohort month.
  retained_users AS (
    SELECT
        ca.user_id,
        ca.cohort_month,
        -- The calendar month we are evaluating retention for
        DATE_TRUNC('month', ca.event_month) AS retention_month,
        -- Count: 1 if the user had an event in this retention_month or later
        CASE WHEN DATE_TRUNC('month', ca.event_month) >= ca.first_month THEN 1 ELSE 0 END AS is_retained
    FROM cohort_assignment ca
),

  -- Step 3: Aggregate counts per cohort and retention month
  cohort_counts AS (
    SELECT
        cohort_month,
        retention_month,
        COUNT(DISTINCT user_id) AS users_in_cohort,
        COUNT(DISTINCT CASE WHEN is_retained = 1 THEN user_id END) AS retained_users,
        -- Raw retention percentage before rounding
        ROUND(
            100.0 * COUNT(DISTINCT CASE WHEN is_retained = 1 THEN user_id END)
            / NULLIF(COUNT(DISTINCT user_id), 0),
            2
        ) AS retention_pct
    FROM retained_users
    GROUP BY cohort_month, retention_month
),

  -- Step 4: Calculate rolling retention (retention from cohort start to any later month)
  rolling_retention AS (
    SELECT
        cohort_month,
        -- Months elapsed since cohort start (0-based)
        EXTRACT(month FROM (retention_month - cohort_month)) AS months_elapsed,
        retention_pct,
        -- Cumulative retention: users who were retained at any point
        -- Here we show point-in-time retention per month offset
        FIRST_VALUE(retention_pct) OVER (
            PARTITION BY cohort_month
            ORDER BY retention_month
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS cumulative_retention
    FROM cohort_counts
)

-- Final report: show retention by cohort month and months elapsed
SELECT
    to_char(cohort_month, 'YYYY-MM') AS cohort_month,
    to_char(retention_month, 'YYYY-MM') AS retention_month,
    months_elapsed,
    users_in_cohort,
    retained_users,
    retention_pct AS "point_in_time_%",
    cumulative_retention AS "cumulative_%"
FROM rolling_retention
ORDER BY cohort_month, months_elapsed;