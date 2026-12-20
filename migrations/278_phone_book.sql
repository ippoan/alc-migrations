-- 電話帳 (phone_book) と、着信に付ける「始業・中間・終業」の印 (phone_calls.tenko_kinds) (足すだけ)
--
-- phone_book: 電話番号に付けた名前
-- 社員でも LINE WORKS のメンバーでもない相手 (取引先等) の名前を、着信履歴 (275 の phone_calls) に出すための表。
-- 書く・読むのは点呼受付の席とシステム管理者 (alc-tenko-worker)。着信の行には写さず、読むときに番号で結び付ける
-- (後から登録しても過去の着信に名前が出る。着信を消しても電話帳は残る)。
--
-- * number: ハイフンを除き、先頭の +81 を 0 にした形 (揃えるのは alc-tenko-worker の SQL)。テナントに 1 行
-- * 電話番号と名前は個人情報なので、消すときは行ごと消す
--
-- phone_calls.tenko_kinds: その着信が何の点呼の電話だったか。人が画面で付ける (複数可、空 = 付けていない)。
--   pre = 始業 / mid = 中間 / post = 終業
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.phone_book (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    number TEXT NOT NULL CHECK (number ~ '^[0-9*#+]{1,32}$'),
    name TEXT NOT NULL CHECK (char_length(name) BETWEEN 1 AND 100),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (tenant_id, number)
);

ALTER TABLE alc_api.phone_book ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.phone_book FORCE ROW LEVEL SECURITY;
CREATE POLICY phone_book_tenant ON alc_api.phone_book
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.phone_book TO alc_api_app;

ALTER TABLE alc_api.phone_calls
    ADD COLUMN tenko_kinds TEXT[] NOT NULL DEFAULT '{}'
        CONSTRAINT phone_calls_tenko_kinds_check CHECK (tenko_kinds <@ ARRAY['pre', 'mid', 'post']);
