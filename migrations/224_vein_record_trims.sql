-- 指静脈の記録から紛れた本を抜いた記録と、重複で止まったときの登録側の記録 (足すだけ。Refs ippoan/alc-app#745)
--
-- 登録がモジュールの重複検査で止まったとき、PC は登録しようとした乗務員 (A) の指の 1 本入りの記録を撮る。
-- 管理者はそれと突き合わせて、相手の乗務員 (B) の記録から紛れている本だけを抜き、その端末だけに配る。

-- 重複で止まったときに PC が撮った A の指の 1 本入りの記録 (base64)。既存の行は NULL
ALTER TABLE alc_api.vein_enroll_collision_notices ADD COLUMN enrolling_capture TEXT NULL;

-- B の記録から本を抜いて組み直した記録 (端末ごと)
--
-- 元の記録 (vein_templates / vein_device_records) は消さず・上書きせず、抜いた記録を別に持つ。
-- vein_device_records を上書きすると、端末向けに混ぜ直す処理で抜いた本が戻るおそれがあるため。
-- 「元に戻す」は reverted_at を入れるだけ。効いている (reverted_at IS NULL) 行は組ごとに 1 つ。
-- RLS・権限は vein_device_exclusions (223) と同じ形。
CREATE TABLE alc_api.vein_record_trims (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    -- 本を抜かれた乗務員 (B)
    employee_id UUID NOT NULL,
    -- 配る端末 (X-Device-Id と同じ値)
    device_id TEXT NOT NULL
        CONSTRAINT vein_record_trims_device_id_check CHECK (char_length(device_id) BETWEEN 1 AND 64),
    -- 抜いた本の位置 (0 始まり、元の記録の中での順)
    removed_indexes INT[] NOT NULL,
    -- 残りの本で組み直した記録 (base64)
    trimmed_record TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    -- 抜いた管理者のログインの user_id (社員 ID ではない)
    created_by_user_id UUID NULL,
    -- 「元に戻す」か B の再登録の時刻。NULL のものが効いている
    reverted_at TIMESTAMPTZ NULL,
    CONSTRAINT vein_record_trims_employee_id_fkey FOREIGN KEY (tenant_id, employee_id)
        REFERENCES alc_api.employees (tenant_id, id) ON DELETE CASCADE
);

CREATE UNIQUE INDEX vein_record_trims_active_key
    ON alc_api.vein_record_trims (tenant_id, employee_id, device_id)
    WHERE reverted_at IS NULL;

ALTER TABLE alc_api.vein_record_trims ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.vein_record_trims FORCE ROW LEVEL SECURITY;
CREATE POLICY vein_record_trims_tenant ON alc_api.vein_record_trims
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない (忘れると本番で 502)
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.vein_record_trims TO alc_api_app;
