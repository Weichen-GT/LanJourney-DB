-- =========================================================================
-- Trend: the Finance category (split from Business) and Entertainment and culture.
-- Design: LanJourney2.0/docs/trend-page.md ("Business and Finance", "Entertainment and culture").
--
-- There is NO staging environment: run this by hand on PROD, BEFORE deploying the backend that
-- builds these stories (until then the old check refuses them and a Trend build fails).
--
-- What it changes:
--   trend_story_category_check  now also allows 'FINANCE' and 'ENTERTAINMENT' (the old list plus two).
-- Stories already filed under BUSINESS stay there.
-- Safe to re-run. No row is changed or deleted, so no backup is needed.
--
-- How to run:
--   PART 1 (changes)  -> run it all (Supabase SQL editor or psql).
--   PART 2 (verify)   -> the single row must show migration_ok = true, checks_run 2.
-- =========================================================================


-- =========================================================================
-- PART 1: changes
-- =========================================================================
BEGIN;

ALTER TABLE trend_story DROP CONSTRAINT IF EXISTS trend_story_category_check;
ALTER TABLE trend_story ADD CONSTRAINT trend_story_category_check
  CHECK (category IN ('WORLD', 'POLITICS', 'BUSINESS', 'FINANCE', 'TECH', 'SCIENCE_HEALTH', 'ENTERTAINMENT'));

COMMIT;


-- =========================================================================
-- PART 2: verify (read-only). migration_ok must be true and checks_run 2.
-- =========================================================================
SELECT bool_and(ok) AS migration_ok,
       count(*)     AS checks_run,
       string_agg(check_name, '; ') FILTER (WHERE NOT ok) AS failed_checks
FROM (
  SELECT 'trend_story category check allows FINANCE, ENTERTAINMENT and the older categories' AS check_name,
         EXISTS (SELECT 1 FROM pg_constraint
                 WHERE conname = 'trend_story_category_check'
                   AND conrelid = 'trend_story'::regclass
                   AND pg_get_constraintdef(oid) LIKE '%ENTERTAINMENT%'
                   AND pg_get_constraintdef(oid) LIKE '%FINANCE%'
                   AND pg_get_constraintdef(oid) LIKE '%POLITICS%'
                   AND pg_get_constraintdef(oid) LIKE '%SCIENCE_HEALTH%') AS ok
  UNION ALL
  SELECT 'every story passes the check',
         NOT EXISTS (SELECT 1 FROM trend_story
                     WHERE category NOT IN ('WORLD', 'POLITICS', 'BUSINESS', 'FINANCE', 'TECH', 'SCIENCE_HEALTH', 'ENTERTAINMENT'))
) checks;


-- =========================================================================
-- Rollback (only if the backend change is rolled back too; its stories must go first):
--   DELETE FROM trend_story WHERE category IN ('FINANCE', 'ENTERTAINMENT');
--   ALTER TABLE trend_story DROP CONSTRAINT IF EXISTS trend_story_category_check;
--   ALTER TABLE trend_story ADD CONSTRAINT trend_story_category_check
--     CHECK (category IN ('WORLD', 'POLITICS', 'BUSINESS', 'TECH', 'SCIENCE_HEALTH'));
-- =========================================================================
