-- 検知器の測定に、人が付ける「始業・中間・終業」の印 (足すだけ)
--
-- 電話の着信履歴と点呼簿に、旧検知機と新しい検知器の測定を行として出し、何の点呼だったかを人が画面で付ける。
-- 着信の行 (275 の phone_calls) には混ぜない。印の付いた測定だけに行が在り、印を全部外したら行ごと消す。
-- 書く・読むのは点呼受付の席とシステム管理者 (alc-tenko-worker)。
-- **アルコールの値は入れない** (旧検知機の記録はサーバーに保存しない決まり。ここに残すのは誰がいつ測ったかまで)。
--
-- * source: legacy = 旧検知機 / session = 新しい検知器 (点呼の記録)
-- * ref: 測定を見分ける鍵。session は点呼の id、legacy は「社員番号 YYYY/MM/DD HH:MM:SS」(記録の文字のまま)。
--   点呼の id へ外部キーは張らない (legacy と同じ列のため。点呼の行が消えても印は害が無い)
-- * employee_code: 社員番号。session は番号の無い社員も在るので NULL 可
-- * tenko_kinds: pre = 始業 / mid = 中間 / post = 終業 (278 の phone_calls.tenko_kinds と同じ。空の行は持たない)
-- * dev: dev端末 (開発用の鍵) が付けた印。本番の印と見分けるため
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.tenko_measurement_marks (
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    source TEXT NOT NULL CHECK (source IN ('legacy', 'session')),
    ref TEXT NOT NULL CHECK (char_length(ref) BETWEEN 1 AND 100),
    employee_code TEXT NULL CHECK (char_length(employee_code) BETWEEN 1 AND 50),
    measured_at TIMESTAMPTZ NOT NULL,
    tenko_kinds TEXT[] NOT NULL
        CHECK (tenko_kinds <@ ARRAY['pre', 'mid', 'post'] AND cardinality(tenko_kinds) > 0),
    dev BOOLEAN NOT NULL DEFAULT false,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (tenant_id, source, ref),
    CONSTRAINT tenko_measurement_marks_legacy_check CHECK (source = 'session' OR employee_code IS NOT NULL)
);
CREATE INDEX idx_tenko_measurement_marks_measured
    ON alc_api.tenko_measurement_marks (tenant_id, measured_at);

ALTER TABLE alc_api.tenko_measurement_marks ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.tenko_measurement_marks FORCE ROW LEVEL SECURITY;
CREATE POLICY tenko_measurement_marks_tenant ON alc_api.tenko_measurement_marks
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.tenko_measurement_marks TO alc_api_app;
