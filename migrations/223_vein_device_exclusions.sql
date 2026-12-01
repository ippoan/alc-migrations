-- 指静脈の照合で、乗務員を端末ごとに一時的に外す印 (足すだけ。Refs ippoan/alc-app#745)
--
-- 指静脈の登録がモジュールの重複検査で止まったとき、管理者は衝突した相手の乗務員を「その端末だけ」一時的に
-- 外せる。外した乗務員がその端末で次に本人確認したら、再登録を促す。印はここに端末ごとの 1 行として持つ。
--
-- vein_device_records.approved_at を流用しない: 「承認待ち」と混ざるうえ、その端末で撮った記録が無い乗務員
-- (行が無い) を外せないため、別の表にする。外すのを止めるときは行を消す。
--
-- RLS・権限は vein_device_records (196) と同じ形 (テナントで分ける。読み書きするロールも同じ)。

CREATE TABLE alc_api.vein_device_exclusions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    employee_id UUID NOT NULL,
    -- 外す端末 (X-Device-Id と同じ値)
    device_id TEXT NOT NULL
        CONSTRAINT vein_device_exclusions_device_id_check CHECK (char_length(device_id) BETWEEN 1 AND 64),
    excluded_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    -- 外した管理者のログインの user_id (社員 ID ではない)
    excluded_by_user_id UUID,
    reason TEXT,
    CONSTRAINT vein_device_exclusions_employee_device_key UNIQUE (tenant_id, employee_id, device_id),
    CONSTRAINT vein_device_exclusions_employee_id_fkey FOREIGN KEY (tenant_id, employee_id)
        REFERENCES alc_api.employees (tenant_id, id) ON DELETE CASCADE
);

ALTER TABLE alc_api.vein_device_exclusions ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.vein_device_exclusions FORCE ROW LEVEL SECURITY;
CREATE POLICY vein_device_exclusions_tenant ON alc_api.vein_device_exclusions
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない (忘れると本番で 502)
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.vein_device_exclusions TO alc_api_app;

-- 登録の重複を管理者へ知らせた記録 (同じ組を 24 時間に 1 通までにする判定に使う)
--
-- 登録しようとした乗務員 (enrolling) の記録が、別の乗務員 (colliding) の記録とその端末で重なったとき、
-- worker は管理者へ知らせ、ここに組ごとの 1 行を置く (同じ組で知らせ直したら notified_at を差し替える)。
-- RLS・権限は vein_device_records (196) と同じ形。
CREATE TABLE alc_api.vein_enroll_collision_notices (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    enrolling_employee_id UUID NOT NULL,
    colliding_employee_id UUID NOT NULL,
    -- 重なった端末 (X-Device-Id と同じ値)
    device_id TEXT NOT NULL
        CONSTRAINT vein_enroll_collision_notices_device_id_check CHECK (char_length(device_id) BETWEEN 1 AND 64),
    notified_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT vein_enroll_collision_notices_pair_device_key
        UNIQUE (tenant_id, enrolling_employee_id, colliding_employee_id, device_id),
    CONSTRAINT vein_enroll_collision_notices_enrolling_employee_id_fkey FOREIGN KEY (tenant_id, enrolling_employee_id)
        REFERENCES alc_api.employees (tenant_id, id) ON DELETE CASCADE,
    CONSTRAINT vein_enroll_collision_notices_colliding_employee_id_fkey FOREIGN KEY (tenant_id, colliding_employee_id)
        REFERENCES alc_api.employees (tenant_id, id) ON DELETE CASCADE
);

ALTER TABLE alc_api.vein_enroll_collision_notices ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.vein_enroll_collision_notices FORCE ROW LEVEL SECURITY;
CREATE POLICY vein_enroll_collision_notices_tenant ON alc_api.vein_enroll_collision_notices
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない (忘れると本番で 502)
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.vein_enroll_collision_notices TO alc_api_app;
