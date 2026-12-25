-- =========================================================================
-- Coffee Chat: new tables coffee_chat, coffee_chat_word and coffee_chat_message.
--
-- Two AI teammates make small talk about an article the reader finished, and invite the reader to
-- join. Separate from the Conversation quiz: nothing is graded and no word status changes.
--
-- No staging: run this by hand on PROD, BEFORE deploying the backend that reads the tables
-- (ddl-auto=validate fails on a missing table). It adds new empty tables and lets ai_call_log accept
-- three more purposes; no existing row is changed, so no backup is needed. Safe to re-run.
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
  IF NOT EXISTS coffee_chat (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES app_user (id) ON DELETE CASCADE,
    article_id UUID REFERENCES article (id) ON DELETE SET NULL,
    status TEXT NOT NULL DEFAULT 'IN_PROGRESS' CHECK (status IN ('IN_PROGRESS', 'COMPLETED')),
    topic TEXT,
    plan TEXT,
    joined_round SMALLINT,
    started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_active_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    completed_at TIMESTAMPTZ
  );

CREATE INDEX IF NOT EXISTS idx_coffee_chat_user_started ON coffee_chat (user_id, started_at DESC);

CREATE TABLE
  IF NOT EXISTS coffee_chat_word (
    chat_id UUID NOT NULL REFERENCES coffee_chat (id) ON DELETE CASCADE,
    meaning_id BIGINT NOT NULL REFERENCES meaning (id) ON DELETE CASCADE,
    PRIMARY KEY (chat_id, meaning_id)
  );

CREATE TABLE
  IF NOT EXISTS coffee_chat_message (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    chat_id UUID NOT NULL REFERENCES coffee_chat (id) ON DELETE CASCADE,
    position INTEGER NOT NULL,
    round INTEGER NOT NULL,
    speaker TEXT NOT NULL CHECK (speaker IN ('MIA', 'LEO', 'USER')),
    move TEXT,
    text TEXT,
    quick_replies TEXT,
    flag TEXT CHECK (flag IN ('OFF_TOPIC', 'INJECTION', 'MODERATION', 'SELF_HARM')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (chat_id, position)
  );

CREATE INDEX IF NOT EXISTS idx_coffee_chat_message_created ON coffee_chat_message (created_at);

-- The AI call log refuses a purpose it does not know, so Coffee Chat's three are added to its list.
ALTER TABLE ai_call_log DROP CONSTRAINT IF EXISTS ai_call_log_purpose_check;
ALTER TABLE ai_call_log ADD CONSTRAINT ai_call_log_purpose_check CHECK (purpose IN (
  'GENERATE', 'REGENERATE', 'SENSE_CONFIRM', 'SENTENCE_REPAIR', 'JUDGE', 'SAFETY', 'INTEREST_LABEL',
  'SUBAREA_PROPOSAL', 'PROFILE_EXTRACTION', 'REWRITE_SELECT', 'SCENARIO_BANK',
  'REWRITE', 'WORD_EXPLAIN', 'QUIZ_BUILD', 'PROFANITY_CHECK', 'CONVERSATION_REPLY', 'CONVERSATION_GRADE',
  'CONVERSATION_SCENARIO', 'CONVERSATION_SAMPLE', 'COFFEE_CHAT_PLAN', 'COFFEE_CHAT_ROUND',
  'COFFEE_CHAT_CHECK', 'OTHER'));

-- Supabase exposes public tables through its REST API; RLS with no policies closes that path.
-- The backend connects as postgres, which bypasses RLS.
ALTER TABLE coffee_chat ENABLE ROW LEVEL SECURITY;
ALTER TABLE coffee_chat_word ENABLE ROW LEVEL SECURITY;
ALTER TABLE coffee_chat_message ENABLE ROW LEVEL SECURITY;

COMMIT;


-- =========================================================================
-- PART 2: verify (read-only). migration_ok must be true and checks_run 6.
-- =========================================================================
SELECT bool_and(ok) AS migration_ok,
       count(*)     AS checks_run,
       string_agg(check_name, '; ') FILTER (WHERE NOT ok) AS failed_checks
FROM (
  SELECT 'coffee_chat has 10 columns' AS check_name,
         (SELECT count(*) FROM information_schema.columns
          WHERE table_schema = 'public' AND table_name = 'coffee_chat') = 10 AS ok
  UNION ALL
  SELECT 'coffee_chat_word has 2 columns',
         (SELECT count(*) FROM information_schema.columns
          WHERE table_schema = 'public' AND table_name = 'coffee_chat_word') = 2
  UNION ALL
  SELECT 'coffee_chat_message has 10 columns',
         (SELECT count(*) FROM information_schema.columns
          WHERE table_schema = 'public' AND table_name = 'coffee_chat_message') = 10
  UNION ALL
  SELECT 'both indexes exist',
         (SELECT count(*) FROM pg_indexes WHERE schemaname = 'public'
            AND indexname IN ('idx_coffee_chat_user_started', 'idx_coffee_chat_message_created')) = 2
  UNION ALL
  SELECT 'row level security on',
         (SELECT bool_and(relrowsecurity) AND count(*) = 3 FROM pg_class
          WHERE oid IN ('public.coffee_chat'::regclass, 'public.coffee_chat_word'::regclass,
                        'public.coffee_chat_message'::regclass))
  UNION ALL
  SELECT 'ai_call_log accepts the new purposes and the old ones',
         COALESCE((SELECT pg_get_constraintdef(oid) LIKE '%COFFEE_CHAT_PLAN%'
                          AND pg_get_constraintdef(oid) LIKE '%COFFEE_CHAT_ROUND%'
                          AND pg_get_constraintdef(oid) LIKE '%COFFEE_CHAT_CHECK%'
                          AND pg_get_constraintdef(oid) LIKE '%CONVERSATION_SAMPLE%'
                   FROM pg_constraint
                   WHERE conrelid = 'public.ai_call_log'::regclass
                     AND conname = 'ai_call_log_purpose_check'),
                  FALSE)
) checks;
