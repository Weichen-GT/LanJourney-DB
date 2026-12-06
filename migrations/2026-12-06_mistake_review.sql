-- =========================================================================
-- Mistakes page: new table mistake_review.
--
-- The Mistakes page lists the words a reader got wrong in Quick Test (read from quiz_item). This
-- table only remembers what the reader did on that page, one row per reader and meaning:
--   last_shown_at: when they last pressed Show. A right Quick Test answer within 24 hours counts as
--                  right but doesn't raise the level (they had just seen the answer).
--   dismissed_at:  when they deleted it from the list. A wrong answer after that brings it back.
-- Deleting never removes quiz_item rows.
--
-- No staging: run this by hand on PROD, BEFORE deploying the backend that reads the table
-- (ddl-auto=validate fails on a missing table). It only ADDS a new empty table; nothing existing is
-- changed, so no backup is needed. Every statement is safe to re-run.
--
-- How to run:
--   PART 1 (changes)  -> run it all (Supabase SQL editor or psql).
--   PART 2 (verify)   -> run it after PART 1; the single row must show migration_ok = true.
-- =========================================================================


-- =========================================================================
-- PART 1: changes
-- =========================================================================
BEGIN;

CREATE TABLE
  IF NOT EXISTS mistake_review (
    user_id UUID NOT NULL REFERENCES app_user (id) ON DELETE CASCADE,
    meaning_id BIGINT NOT NULL REFERENCES meaning (id) ON DELETE CASCADE,
    last_shown_at TIMESTAMPTZ,
    dismissed_at TIMESTAMPTZ,
    PRIMARY KEY (user_id, meaning_id)
  );

-- Supabase exposes public tables through its REST API; RLS with no policies closes that path.
-- The backend connects as postgres, which bypasses RLS.
ALTER TABLE mistake_review ENABLE ROW LEVEL SECURITY;

COMMIT;


-- =========================================================================
-- PART 2: verify (read-only). migration_ok must be true and checks_run 4.
-- =========================================================================
SELECT bool_and(ok) AS migration_ok,
       count(*)     AS checks_run,
       string_agg(check_name, '; ') FILTER (WHERE NOT ok) AS failed_checks
FROM (
  SELECT 'table mistake_review exists' AS check_name,
         to_regclass('public.mistake_review') IS NOT NULL AS ok
  UNION ALL
  SELECT 'columns user_id, meaning_id, last_shown_at, dismissed_at',
         (SELECT count(*) FROM information_schema.columns
          WHERE table_schema = 'public' AND table_name = 'mistake_review'
            AND column_name IN ('user_id', 'meaning_id', 'last_shown_at', 'dismissed_at')) = 4
  UNION ALL
  SELECT 'primary key (user_id, meaning_id)',
         EXISTS (SELECT 1 FROM pg_constraint
                 WHERE conrelid = 'public.mistake_review'::regclass AND contype = 'p'
                   AND pg_get_constraintdef(oid) = 'PRIMARY KEY (user_id, meaning_id)')
  UNION ALL
  SELECT 'row level security on',
         (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.mistake_review'::regclass)
) checks;
