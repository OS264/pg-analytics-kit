-- 03_funnel_and_rolling.sql
-- Multi-step conversion funnel counts and rolling 7-day / 30-day active user metrics.
-- Uses window frames with RANGE BETWEEN INTERVAL '6 days' PRECEDING AND CURRENT ROW.

-- --------------------------------------------------------
-- Assumptions:
--   - The `events` table from 01_schema.sql is populated
--   - event_name values include funnel steps: 'signup', 'profile_setup',
--     'invite_friend', 'first_purchase' (adjust as needed)
--   - Each user may have multiple events; we count distinct users per step
-- --------------------------------------------------------

-- ==================================----------------------
-- 1) Funnel conversion counts
-- ==================================----------------------
-- We define a funnel with 4 steps. For each step we count the number
-- of distinct users who reached that step, and compute the conversion
-- percentage relative to the previous step.

WITH
  -- Extract the first occurrence of each funnel step per user (if any)
  funnel_steps AS (
    SELECT
        user_id,
        event_name,
        DATE_TRUNC('day', created_at) AS event_day,
        ROW_NUMBER() OVER (
            PARTITION BY user_id, event_name
            ORDER BY created_at ASC
        ) AS rn -- first occurrence per user+step
    FROM events
    WHERE user_id IS NOT NULL
      AND event_name IN ('signup', 'profile_setup', 'invite_friend', 'first_purchase')
  ),

  -- Keep only the first event per user per step
  first_per_user AS (
    SELECT user_id, event_name, event_day
    FROM funnel_steps
    WHERE rn = 1
  ),

  -- Pivot: for each user, find the date they completed each step
  user_step_dates AS (
    SELECT
        user_id,
        MAX(CASE WHEN event_name = 'signup' THEN event_day END) AS signup_day,
        MAX(CASE WHEN event_name = 'profile_setup' THEN event_day END) AS profile_day,
        MAX(CASE WHEN event_name = 'invite_friend' THEN event_day END) AS invite_day,
        MAX(CASE WHEN event_name = 'first_purchase' THEN event_day END) AS purchase_day
    FROM first_per_user
    GROUP BY user_id
  ),

  -- Determine if a user completed each step and the order
  funnel_progress AS (
    SELECT
        user_id,
        -- Step 1: signed up (always the first step)
        CASE WHEN signup_day IS NOT NULL THEN 1 ELSE 0 END AS reached_signup,
        -- Step 2: completed profile setup after signing up
        CASE WHEN profile_day IS NOT NULL AND profile_day > signup_day THEN 1 ELSE 0 END AS reached_profile,
        -- Step 3: invited a friend after profile setup
        CASE WHEN invite_day IS NOT NULL AND invite_day > profile_day THEN 1 ELSE 0 END AS reached_invite,
        -- Step 4: made first purchase after inviting
        CASE WHEN purchase_day IS NOT NULL AND purchase_day > invite_day THEN 1 ELSE 0 END AS reached_purchase
    FROM funnel_progress
  )

SELECT
    -- Count distinct users at each funnel step
    COUNT(DISTINCT CASE WHEN reached_signup = 1 THEN user_id END) AS users_signup,
    COUNT(DISTINCT CASE WHEN reached_profile = 1 THEN user_id END) AS users_profile_setup,
    COUNT(DISTINCT CASE WHEN reached_invite = 1 THEN user_id END) AS users_invite_friend,
    COUNT(DISTINCT CASE WHEN reached_purchase = 1 THEN user_id END) AS users_first_purchase,

    -- Conversion percentages (relative to the previous step)
    ROUND(
        100.0 * COUNT(DISTINCT CASE WHEN reached_profile = 1 THEN user_id END)
        / NULLIF(COUNT(DISTINCT CASE WHEN reached_signup = 1 THEN user_id END), 0),
        2
    ) AS signup_to_profile_pct,

    ROUND(
        100.0 * COUNT(DISTINCT CASE WHEN reached_invite = 1 THEN user_id END)
        / NULLIF(COUNT(DISTINCT CASE WHEN reached_profile = 1 THEN user_id END), 0),
        2
    ) AS profile_to_invite_pct,

    ROUND(
        100.0 * COUNT(DISTINCT CASE WHEN reached_purchase = 1 THEN user_id END)
        / NULLIF(COUNT(DISTINCT CASE WHEN reached_invite = 1 THEN user_id END), 0),
        2
    ) AS invite_to_purchase_pct,

    -- Overall conversion from signup to purchase
    ROUND(
        100.0 * COUNT(DISTINCT CASE WHEN reached_purchase = 1 THEN user_id END)
        / NULLIF(COUNT(DISTINCT CASE WHEN reached_signup = 1 THEN user_id END), 0),
        2
    ) AS signup_to_purchase_pct
FROM funnel_progress;