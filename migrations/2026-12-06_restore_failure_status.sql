-- 2026-12-06: one reader was marked wrong for a correct answer.
-- Quick Test asked "The marketing campaign was a complete ___" with "success" as a wrong option
-- (backend fix: branch quiz-fallback-options). The reader picked success, and "failure"
-- (meaning 13853) dropped from status 1 to 0. This puts it back to 1.
-- Guarded: changes nothing if the word was reviewed again since that answer.

BEGIN;

UPDATE user_meaning
SET status = 1
WHERE user_id = '0aebcc31-a176-1285-81a1-76276c200001'
  AND meaning_id = 13853
  AND status = 0
  AND last_reviewed_at = timestamptz '2026-12-06 20:01:58.452016+00';

COMMIT;

-- Verify: expect status 1.
SELECT status, last_reviewed_at
FROM user_meaning
WHERE user_id = '0aebcc31-a176-1285-81a1-76276c200001' AND meaning_id = 13853;
