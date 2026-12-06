-- =========================================================================
-- Quick Test "Too easy": quiz_item.result may be 'SKIPPED'.
--
-- The reader can press "Too easy" on any Quick Test question, before or after answering. Before
-- answering, the question is saved as SKIPPED (no answer given) and the meaning goes to status 8.
-- The old check only allowed RIGHT / ALMOST / WRONG, so it is replaced with one that also allows
-- SKIPPED. The new check has the name Postgres gives the check in schema.sql
-- (quiz_item_result_check).
--
-- No staging: run this by hand on PROD, BEFORE deploying the backend that writes SKIPPED. It only
-- widens a check; no rows are changed, so no backup is needed. Every statement is safe to re-run.
--
-- How to run:
--   PART 1 (changes)  -> run it all (Supabase SQL editor or psql).
--   PART 2 (verify)   -> run it after PART 1; the single row must show migration_ok = true.
-- =========================================================================


-- =========================================================================
-- PART 1: changes
-- =========================================================================
BEGIN;

DO $$
DECLARE c record;
BEGIN
  FOR c IN
    SELECT conname FROM pg_constraint
    WHERE conrelid = 'quiz_item'::regclass AND contype = 'c'
      AND pg_get_constraintdef(oid) LIKE '%result%'
  LOOP
    EXECUTE format('ALTER TABLE quiz_item DROP CONSTRAINT %I', c.conname);
  END LOOP;
END $$;

ALTER TABLE quiz_item
  ADD CONSTRAINT quiz_item_result_check
  CHECK (result IN ('RIGHT', 'ALMOST', 'WRONG', 'SKIPPED'));

COMMIT;


-- =========================================================================
-- PART 2: verify (read-only). migration_ok must be true and checks_run 2.
-- =========================================================================
SELECT bool_and(ok) AS migration_ok,
       count(*)     AS checks_run,
       string_agg(check_name, '; ') FILTER (WHERE NOT ok) AS failed_checks
FROM (
  SELECT 'one check on quiz_item.result, allowing SKIPPED' AS check_name,
         (SELECT count(*) FROM pg_constraint
          WHERE conrelid = 'quiz_item'::regclass AND contype = 'c'
            AND pg_get_constraintdef(oid) LIKE '%result%'
            AND pg_get_constraintdef(oid) LIKE '%SKIPPED%') = 1
         AND (SELECT count(*) FROM pg_constraint
              WHERE conrelid = 'quiz_item'::regclass AND contype = 'c'
                AND pg_get_constraintdef(oid) LIKE '%result%') = 1 AS ok
  UNION ALL
  SELECT 'existing results all still allowed',
         NOT EXISTS (SELECT 1 FROM quiz_item
                     WHERE result IS NOT NULL
                       AND result NOT IN ('RIGHT', 'ALMOST', 'WRONG', 'SKIPPED'))
) checks;
