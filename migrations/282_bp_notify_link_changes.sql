-- 着信履歴から LINE WORKS の人と社員を結び付けた記録 (足すだけ。追記だけの表)
--
-- 電話の着信履歴の画面で、着信の番号の持ち主 (LINE WORKS の人) を社員に結び付けると、
-- 血圧の通知の設定 (186 の bp_notify_settings.lineworks_user_id) に書く。この結び付けは血圧の結果の宛先と
-- 権限の判定に使われるので、いつ・どの席 (またはログイン) が・どの社員に結び付けたかを、同じ transaction で 1 行残す。
-- 書くのは alc-tenko-worker。
--
-- * employee_id: 結び付けられた社員
-- * device_id・seat_manager_id: 席の鍵で結び付けたときの、席の端末 ID (247 と同じ値・同じ形) と、
--   そのとき席に登録されていた運行管理者。ログインで結び付けたときは NULL
-- * user_id: ログイン (システム管理者) で結び付けたときの利用者。席の鍵のときは NULL。
--   利用者を消しても記録を残すため、外部キーは張らない
-- * 氏名・電話番号・LINE WORKS の userId は残さない
--
-- 改ざん防止で UPDATE・DELETE を trigger で拒む (220・235・247 と同じ)。
-- 外部キーは (tenant_id, 列) の複合 (172)。社員を消すときに行が残っていれば拒まれる (= 気付ける。247 と同じ)。
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.bp_notify_link_changes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    employee_id UUID NOT NULL,
    device_id TEXT NULL CHECK (device_id ~ '^[A-Za-z0-9:_-]{1,64}$'),
    seat_manager_id UUID NULL,
    user_id UUID NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    -- だれが結び付けたかの無い行を作らない
    CONSTRAINT bp_notify_link_changes_actor_check
        CHECK (user_id IS NOT NULL OR (device_id IS NOT NULL AND seat_manager_id IS NOT NULL)),
    CONSTRAINT bp_notify_link_changes_employee_id_fkey FOREIGN KEY (tenant_id, employee_id)
        REFERENCES alc_api.employees (tenant_id, id),
    CONSTRAINT bp_notify_link_changes_seat_manager_id_fkey FOREIGN KEY (tenant_id, seat_manager_id)
        REFERENCES alc_api.employees (tenant_id, id)
);
CREATE INDEX idx_bp_notify_link_changes_created
    ON alc_api.bp_notify_link_changes (tenant_id, created_at DESC);

ALTER TABLE alc_api.bp_notify_link_changes ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.bp_notify_link_changes FORCE ROW LEVEL SECURITY;
CREATE POLICY bp_notify_link_changes_tenant ON alc_api.bp_notify_link_changes
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.bp_notify_link_changes TO alc_api_app;

-- 改ざん防止: 追記だけ (UPDATE / DELETE を拒む)
CREATE FUNCTION alc_api.prevent_bp_notify_link_change_modification()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = alc_api
AS $$
BEGIN
    RAISE EXCEPTION 'bp_notify_link_changes cannot be modified or deleted (tamper prevention)';
END;
$$;

CREATE TRIGGER trg_prevent_bp_notify_link_change_update
    BEFORE UPDATE ON alc_api.bp_notify_link_changes
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_bp_notify_link_change_modification();

CREATE TRIGGER trg_prevent_bp_notify_link_change_delete
    BEFORE DELETE ON alc_api.bp_notify_link_changes
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_bp_notify_link_change_modification();
