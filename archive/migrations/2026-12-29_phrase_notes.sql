-- =========================================================================
-- Phrase notes: phrases in an article whose meaning is not clear from their words ("on the fence"),
-- underlined with a short plain note, like names and terms.
-- Design: LanJourney2.0/docs/rewrite-pipeline.md ("Phrase notes").
--
-- 1. article_term.kind may now be PHRASE.
-- 2. ai_call_log.purpose may now be PHRASE_NOTES: the AI call that finds the phrases.
--
-- No staging: run this by hand on PROD, BEFORE deploying the backend that finds phrases (saving a
-- PHRASE row fails on the old check, and the article is then not saved at all). It only widens two
-- checks; no existing row is changed, so no backup is needed. Safe to re-run.
--
-- How to run:
--   PART 1 (changes)  -> run it all (Supabase SQL editor or psql).
--   PART 2 (verify)   -> run it after PART 1; the single row must show migration_ok = true.
-- =========================================================================


-- =========================================================================
-- PART 1: changes
-- =========================================================================
BEGIN;

ALTER TABLE article_term DROP CONSTRAINT IF EXISTS article_term_kind_check;
ALTER TABLE article_term
  ADD CONSTRAINT article_term_kind_check
  CHECK (kind IN ('NAME', 'TITLE', 'TERM', 'SHORT_FORM', 'PHRASE'));

ALTER TABLE ai_call_log DROP CONSTRAINT IF EXISTS ai_call_log_purpose_check;
ALTER TABLE ai_call_log ADD CONSTRAINT ai_call_log_purpose_check CHECK (purpose IN (
  'GENERATE', 'REGENERATE', 'SENSE_CONFIRM', 'SENTENCE_REPAIR', 'JUDGE', 'SAFETY', 'INTEREST_LABEL',
  'SUBAREA_PROPOSAL', 'PROFILE_EXTRACTION', 'REWRITE_SELECT', 'SCENARIO_BANK',
  'REWRITE', 'WORD_EXPLAIN', 'QUIZ_BUILD', 'PROFANITY_CHECK', 'CONVERSATION_REPLY', 'CONVERSATION_GRADE',
  'CONVERSATION_SCENARIO', 'CONVERSATION_SAMPLE', 'COFFEE_CHAT_PLAN', 'COFFEE_CHAT_ROUND',
  'COFFEE_CHAT_CHECK', 'PHRASE_NOTES', 'OTHER'));

COMMIT;


-- =========================================================================
-- PART 2: verify (read-only). migration_ok must be true and checks_run 2.
-- =========================================================================
SELECT bool_and(ok) AS migration_ok,
       count(*)     AS checks_run,
       string_agg(check_name, '; ') FILTER (WHERE NOT ok) AS failed_checks
FROM (
  SELECT 'article_term accepts PHRASE and the old kinds' AS check_name,
         COALESCE((SELECT pg_get_constraintdef(oid) LIKE '%PHRASE%'
                          AND pg_get_constraintdef(oid) LIKE '%SHORT_FORM%'
                   FROM pg_constraint
                   WHERE conrelid = 'public.article_term'::regclass
                     AND conname = 'article_term_kind_check'), FALSE) AS ok
  UNION ALL
  SELECT 'ai_call_log accepts PHRASE_NOTES and the old purposes',
         COALESCE((SELECT pg_get_constraintdef(oid) LIKE '%PHRASE_NOTES%'
                          AND pg_get_constraintdef(oid) LIKE '%COFFEE_CHAT_CHECK%'
                   FROM pg_constraint
                   WHERE conrelid = 'public.ai_call_log'::regclass
                     AND conname = 'ai_call_log_purpose_check'), FALSE)
) checks;


-- =========================================================================
-- Rollback (only after the backend change is rolled back; removes the saved phrase notes):
--   DELETE FROM article_term WHERE kind = 'PHRASE';
--   UPDATE ai_call_log SET purpose = 'OTHER' WHERE purpose = 'PHRASE_NOTES';
--   then add both checks again without PHRASE and PHRASE_NOTES.
-- =========================================================================
