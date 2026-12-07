-- =========================================================================
-- Onboarding confidence: app_user.seed_check_share (10 / 20 / 30, default 30).
--
-- After the onboarding quiz the reader says how sure they are of the estimate: very confident,
-- confident, or not sure. Quick Test then spot-checks only the rarest 10%, 20% or 30% of their
-- onboarding-seeded words (before this, always 30%). Every existing reader gets 30, so nothing
-- changes for them.
--
-- No staging: run this by hand on PROD, BEFORE deploying the backend that reads the column. It
-- only adds a column with a default; no existing values change, so no backup is needed. Every
-- statement is safe to re-run.
--
-- How to run:
--   PART 1 (changes)  -> run it all (Supabase SQL editor or psql).
--   PART 2 (verify)   -> run it after PART 1; the single row must show migration_ok = true.
-- =========================================================================


-- =========================================================================
-- PART 1: changes
-- =========================================================================
BEGIN;

ALTER TABLE app_user
  ADD COLUMN IF NOT EXISTS seed_check_share INT NOT NULL DEFAULT 30;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint
                 WHERE conrelid = 'app_user'::regclass
                   AND conname = 'app_user_seed_check_share_check') THEN
    ALTER TABLE app_user
      ADD CONSTRAINT app_user_seed_check_share_check CHECK (seed_check_share IN (10, 20, 30));
  END IF;
END $$;

COMMIT;


-- =========================================================================
-- PART 2: verify (read-only). migration_ok must be true and checks_run 3.
-- =========================================================================
SELECT bool_and(ok) AS migration_ok,
       count(*)     AS checks_run,
       string_agg(check_name, '; ') FILTER (WHERE NOT ok) AS failed_checks
FROM (
  SELECT 'column app_user.seed_check_share, int, not null, default 30' AS check_name,
         EXISTS (SELECT 1 FROM information_schema.columns
                 WHERE table_name = 'app_user' AND column_name = 'seed_check_share'
                   AND data_type = 'integer' AND is_nullable = 'NO'
                   AND column_default = '30') AS ok
  UNION ALL
  SELECT 'check allows only 10, 20, 30',
         EXISTS (SELECT 1 FROM pg_constraint
                 WHERE conrelid = 'app_user'::regclass
                   AND conname = 'app_user_seed_check_share_check')
  UNION ALL
  SELECT 'every existing reader is at 30',
         NOT EXISTS (SELECT 1 FROM app_user WHERE seed_check_share <> 30)
) checks;
