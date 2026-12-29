-- =========================================================================
-- Same-meaning links, round 2 (data only): 12 more groups, 16 more links.
--
-- Same idea as round 1 (archive/migrations/2026-12-22_same_meaning_links.sql): same_as_id points at the
-- group's main meaning, and a reader who has one meaning of a group is treated as having all of it.
-- Nothing is deleted or merged. The backend already reads the column, so no deploy is needed.
--
-- The groups are the pairs with round = 2 in LanJourney-lib/data/similar_meanings_review.csv,
-- approved by the owner 2026-12-28. Needs round 1 to have run. Safe to re-run.
--
-- Undo: UPDATE meaning m SET same_as_id = NULL FROM vocabulary v
--       WHERE v.id = m.vocab_id AND LOWER(v.term) IN ('gone', 'truth', 'growth', 'active', 'opened', 'powerful', 'produce', 'drama', 'improved', 'empire', 'improvement', 'hip');
--       (round 1 linked no meaning of these words)
--
-- How to run:
--   PART 1 (changes)  -> run it all (Supabase SQL editor or psql).
--   PART 2 (verify)   -> run it after PART 1; the single row must show migration_ok = true.
-- =========================================================================


-- =========================================================================
-- PART 1: changes
-- =========================================================================
BEGIN;

WITH same_group (term, sense_ids) AS (
  VALUES
    ('gone', 'a#739426 a#96726'),
    ('truth', 'n#5827597 n#13979774 n#6736815'),
    ('growth', 'n#13510240 n#13511546'),
    ('active', 'a#38863 a#1519363'),
    ('opened', 'a#1658803 a#2094323'),
    ('powerful', 'a#1831389 a#1836317'),
    ('produce', 'v#1756303 v#1624592'),
    ('drama', 'n#7021061 n#6387777'),
    ('improved', 'a#1291519 a#232695'),
    ('empire', 'n#8575019 n#8069165 n#8422680'),
    ('improvement', 'n#7371988 n#249844 n#14445583'),
    ('hip', 'n#5563958 n#5604406 n#5603759')
), member AS (
  SELECT m.id,
         FIRST_VALUE(m.id) OVER (PARTITION BY g.term ORDER BY m.rank, m.id) AS main_id
  FROM same_group g
  JOIN vocabulary v ON LOWER(v.term) = g.term
  JOIN meaning m ON m.vocab_id = v.id AND m.wordnet_sense_id = ANY (STRING_TO_ARRAY(g.sense_ids, ' '))
)
UPDATE meaning m
SET same_as_id = NULLIF(member.main_id, m.id)
FROM member
WHERE m.id = member.id;

COMMIT;


-- =========================================================================
-- PART 2: verify (expect migration_ok = true, checks_run = 4, failed_checks empty)
-- =========================================================================
WITH same_group (term, sense_ids) AS (
  VALUES
    ('gone', 'a#739426 a#96726'),
    ('truth', 'n#5827597 n#13979774 n#6736815'),
    ('growth', 'n#13510240 n#13511546'),
    ('active', 'a#38863 a#1519363'),
    ('opened', 'a#1658803 a#2094323'),
    ('powerful', 'a#1831389 a#1836317'),
    ('produce', 'v#1756303 v#1624592'),
    ('drama', 'n#7021061 n#6387777'),
    ('improved', 'a#1291519 a#232695'),
    ('empire', 'n#8575019 n#8069165 n#8422680'),
    ('improvement', 'n#7371988 n#249844 n#14445583'),
    ('hip', 'n#5563958 n#5604406 n#5603759')
), member AS (
  SELECT m.id,
         FIRST_VALUE(m.id) OVER (PARTITION BY g.term ORDER BY m.rank, m.id) AS main_id
  FROM same_group g
  JOIN vocabulary v ON LOWER(v.term) = g.term
  JOIN meaning m ON m.vocab_id = v.id AND m.wordnet_sense_id = ANY (STRING_TO_ARRAY(g.sense_ids, ' '))
)
SELECT bool_and(ok) AS migration_ok,
       count(*)     AS checks_run,
       string_agg(check_name, '; ') FILTER (WHERE NOT ok) AS failed_checks
FROM (
  SELECT '28 meanings in 12 groups, 16 of them linked to their main meaning' AS check_name,
         (SELECT count(*) = 28 AND count(DISTINCT member.main_id) = 12
                 AND count(*) FILTER (WHERE m.same_as_id = member.main_id) = 16
          FROM member JOIN meaning m ON m.id = member.id) AS ok
  UNION ALL
  SELECT '455 meanings are linked in all (439 + 16)',
         (SELECT count(*) FROM meaning WHERE same_as_id IS NOT NULL) = 455
  UNION ALL
  SELECT 'links stay within one word and part of speech',
         NOT EXISTS (SELECT 1 FROM meaning m JOIN meaning main ON main.id = m.same_as_id
                     WHERE main.vocab_id <> m.vocab_id
                        OR main.part_of_speech IS DISTINCT FROM m.part_of_speech)
  UNION ALL
  SELECT 'no link points at another linked meaning',
         NOT EXISTS (SELECT 1 FROM meaning m JOIN meaning main ON main.id = m.same_as_id
                     WHERE main.same_as_id IS NOT NULL)
) checks;
