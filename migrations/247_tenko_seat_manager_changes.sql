-- IT点呼の席の運行管理者の交代の記録 (足すだけ。追記だけの表)
--
-- IT点呼の受け画面 (alc-app の TenkoItAdminView) は「この席の運行管理者」を社員番号・カード・指静脈で登録し、
-- 席 (ブラウザ) に覚えさせる。いつ誰から誰に代わったかを残し、システム管理者 (admin) が営業所ごとに見る。
-- 書くのは運行管理者席の鍵 (device-tenko-manager) だけ、読むのは admin だけ (alc-tenko-worker)。
--
-- * device_id: 席の端末 ID (auth-worker が付ける `X-Device-Id`。207 tenko_office_devices と同じ値・同じ形)。
--   登録簿は別の DB に在るので外部キーは張らない。営業所は読むときに 207 で引く
-- * employee_id: 登録された運行管理者 / previous_employee_id: その席の直前の運行管理者 (初めての登録は NULL)
-- * method: 登録のしかた (code = 社員番号 / card = IC カード・免許証 / vein = 指静脈)
-- * dev: dev端末 (開発用の鍵) の席の行。本番の行と並べて見分けるため
--
-- 改ざん防止で UPDATE・DELETE を trigger で拒む (220・235 と同じ)。
-- 外部キーは (tenant_id, 列) の複合 (172)。社員を消すときに行が残っていれば拒まれる (= 気付ける。235 と同じ)。
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.tenko_seat_manager_changes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    device_id TEXT NOT NULL CHECK (device_id ~ '^[A-Za-z0-9:_-]{1,64}$'),
    employee_id UUID NOT NULL,
    previous_employee_id UUID NULL,
    method TEXT NOT NULL CHECK (method IN ('code', 'card', 'vein')),
    dev BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT tenko_seat_manager_changes_employee_id_fkey FOREIGN KEY (tenant_id, employee_id)
        REFERENCES alc_api.employees (tenant_id, id),
    CONSTRAINT tenko_seat_manager_changes_previous_employee_id_fkey FOREIGN KEY (tenant_id, previous_employee_id)
        REFERENCES alc_api.employees (tenant_id, id)
);
CREATE INDEX idx_tenko_seat_manager_changes_device
    ON alc_api.tenko_seat_manager_changes (tenant_id, device_id, created_at DESC);
CREATE INDEX idx_tenko_seat_manager_changes_created
    ON alc_api.tenko_seat_manager_changes (tenant_id, created_at DESC);

ALTER TABLE alc_api.tenko_seat_manager_changes ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.tenko_seat_manager_changes FORCE ROW LEVEL SECURITY;
CREATE POLICY tenko_seat_manager_changes_tenant ON alc_api.tenko_seat_manager_changes
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.tenko_seat_manager_changes TO alc_api_app;

-- 改ざん防止: 追記だけ (UPDATE / DELETE を拒む)
CREATE FUNCTION alc_api.prevent_tenko_seat_manager_change_modification()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = alc_api
AS $$
BEGIN
    RAISE EXCEPTION 'tenko_seat_manager_changes cannot be modified or deleted (tamper prevention)';
END;
$$;

CREATE TRIGGER trg_prevent_tenko_seat_manager_change_update
    BEFORE UPDATE ON alc_api.tenko_seat_manager_changes
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_tenko_seat_manager_change_modification();

CREATE TRIGGER trg_prevent_tenko_seat_manager_change_delete
    BEFORE DELETE ON alc_api.tenko_seat_manager_changes
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_tenko_seat_manager_change_modification();
