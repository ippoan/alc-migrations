-- CI の replay job 専用の検査 (migration 268)。crate には含めない。
--
-- 268 (通知のグループ「点呼通知」→「IT点呼通知」) は、replay では空の表に当たるので何もしない。
-- ここでは全 migration を流した後の DB に「点呼通知」を持つテナントを作り、268 の本文をもう一度流して
-- (2 回目も流して冪等であることも) 確かめる:
--   A. 「点呼通知」だけのテナント 2 つ → 両方とも「IT点呼通知」になり、グループの id とメンバーはそのまま
--   B. 「点呼通知」と「IT点呼通知」の両方を持つテナント → 旧名の行が消え、メンバーは新名の行に重複なしで集まる
--   C. 関係ないグループの名前は変わらない
-- superuser で流す (migration と同じく RLS を越える)。1 transaction で流して ROLLBACK するので、DB には何も残らない。
-- tenant はその場で作る (実在の id は書かない)。repo の直下から流す (\i の path)。
--
--   psql -v ON_ERROR_STOP=1 -f ci/check_notify_group_it_tenko_name.sql

\set ON_ERROR_STOP on
SET plpgsql.check_asserts = on;

BEGIN;

CREATE TEMP TABLE ci_rename (k TEXT PRIMARY KEY, id UUID NOT NULL) ON COMMIT DROP;

DO $$
DECLARE
    ta UUID := gen_random_uuid();
    tb UUID := gen_random_uuid();
    tc UUID := gen_random_uuid();
    r1 UUID; r2 UUID; r3 UUID; r4 UUID;
    ga UUID; gb UUID; gc_old UUID; gc_new UUID;
BEGIN
    INSERT INTO alc_api.tenants (id, name) VALUES
        (ta, 'ci check rename a'), (tb, 'ci check rename b'), (tc, 'ci check rename c');

    INSERT INTO alc_api.notify_recipients (tenant_id, name, provider, email)
    VALUES (ta, 'a1', 'email', 'a1@example.invalid') RETURNING id INTO r1;
    INSERT INTO alc_api.notify_recipients (tenant_id, name, provider, email)
    VALUES (tc, 'c1', 'email', 'c1@example.invalid') RETURNING id INTO r2;
    INSERT INTO alc_api.notify_recipients (tenant_id, name, provider, email)
    VALUES (tc, 'c2', 'email', 'c2@example.invalid') RETURNING id INTO r3;
    INSERT INTO alc_api.notify_recipients (tenant_id, name, provider, email)
    VALUES (tc, 'c3', 'email', 'c3@example.invalid') RETURNING id INTO r4;

    INSERT INTO alc_api.notify_groups (tenant_id, name) VALUES (ta, '点呼通知') RETURNING id INTO ga;
    INSERT INTO alc_api.notify_groups (tenant_id, name) VALUES (tb, '点呼通知') RETURNING id INTO gb;
    INSERT INTO alc_api.notify_groups (tenant_id, name) VALUES (tc, '点呼通知') RETURNING id INTO gc_old;
    INSERT INTO alc_api.notify_groups (tenant_id, name) VALUES (tc, 'IT点呼通知') RETURNING id INTO gc_new;
    INSERT INTO alc_api.notify_groups (tenant_id, name) VALUES (ta, '点呼簿');

    -- A: a1 は ga のメンバー。C: 旧名に c1・c2、新名に c2・c3 (c2 が重複)
    INSERT INTO alc_api.notify_recipient_groups (group_id, recipient_id) VALUES
        (ga, r1), (gc_old, r2), (gc_old, r3), (gc_new, r3), (gc_new, r4);

    INSERT INTO ci_rename VALUES
        ('ta', ta), ('tb', tb), ('tc', tc), ('ga', ga), ('gb', gb), ('gc_new', gc_new),
        ('r1', r1), ('r2', r2), ('r3', r3), ('r4', r4);
END
$$;

\i migrations/268_notify_groups_it_tenko_name.sql

CREATE TEMP TABLE ci_rename_snapshot ON COMMIT DROP AS
SELECT g.id, g.tenant_id, g.name, m.recipient_id
  FROM alc_api.notify_groups g
  LEFT JOIN alc_api.notify_recipient_groups m ON m.group_id = g.id
 WHERE g.tenant_id IN (SELECT id FROM ci_rename WHERE k IN ('ta', 'tb', 'tc'));

-- 2 回目 (冪等)
\i migrations/268_notify_groups_it_tenko_name.sql

DO $$
DECLARE
    v JSONB := (SELECT jsonb_object_agg(k, id) FROM ci_rename);
    ta UUID := v->>'ta'; tb UUID := v->>'tb'; tc UUID := v->>'tc';
    ga UUID := v->>'ga'; gb UUID := v->>'gb'; gc_new UUID := v->>'gc_new';
    r1 UUID := v->>'r1'; r2 UUID := v->>'r2'; r3 UUID := v->>'r3'; r4 UUID := v->>'r4';
BEGIN
    ASSERT NOT EXISTS (
        SELECT 1 FROM alc_api.notify_groups WHERE tenant_id IN (ta, tb, tc) AND name = '点呼通知'
    ), '旧名「点呼通知」の行が残っている';

    -- A: id はそのまま、名前だけ変わる
    ASSERT (SELECT name FROM alc_api.notify_groups WHERE id = ga) = 'IT点呼通知', 'A: テナント a の名前が変わっていない';
    ASSERT (SELECT name FROM alc_api.notify_groups WHERE id = gb) = 'IT点呼通知', 'A: テナント b の名前が変わっていない';
    ASSERT (SELECT array_agg(recipient_id) FROM alc_api.notify_recipient_groups WHERE group_id = ga) = ARRAY[r1],
        'A: テナント a のメンバーが変わった';

    -- B: テナント c は新名の行 1 つに c1・c2・c3 が重複なしで集まる
    ASSERT (SELECT count(*) FROM alc_api.notify_groups WHERE tenant_id = tc AND name = 'IT点呼通知') = 1,
        'B: テナント c の「IT点呼通知」が 1 行でない';
    ASSERT (SELECT id FROM alc_api.notify_groups WHERE tenant_id = tc AND name = 'IT点呼通知') = gc_new,
        'B: テナント c の「IT点呼通知」が元からの行でない';
    ASSERT (SELECT array_agg(recipient_id ORDER BY recipient_id) FROM alc_api.notify_recipient_groups WHERE group_id = gc_new)
         = (SELECT array_agg(x ORDER BY x) FROM unnest(ARRAY[r2, r3, r4]) x),
        'B: テナント c のメンバーが c1・c2・c3 でない';
    ASSERT (SELECT count(*) FROM alc_api.notify_groups WHERE tenant_id = tc) = 1, 'B: テナント c のグループの数が 1 でない';

    -- C: 関係ないグループはそのまま
    ASSERT EXISTS (SELECT 1 FROM alc_api.notify_groups WHERE tenant_id = ta AND name = '点呼簿'), 'C: 「点呼簿」が消えた';

    -- 冪等: 2 回目の前後で何も変わらない
    ASSERT NOT EXISTS (
        (SELECT * FROM ci_rename_snapshot
         EXCEPT
         SELECT g.id, g.tenant_id, g.name, m.recipient_id
           FROM alc_api.notify_groups g
           LEFT JOIN alc_api.notify_recipient_groups m ON m.group_id = g.id
          WHERE g.tenant_id IN (ta, tb, tc))
        UNION ALL
        (SELECT g.id, g.tenant_id, g.name, m.recipient_id
           FROM alc_api.notify_groups g
           LEFT JOIN alc_api.notify_recipient_groups m ON m.group_id = g.id
          WHERE g.tenant_id IN (ta, tb, tc)
         EXCEPT
         SELECT * FROM ci_rename_snapshot)
    ), '冪等でない: 2 回目で行が変わった';
END
$$;

ROLLBACK;
