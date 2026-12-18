-- 新しく登録された車両の手続きの印 (足すだけ)
--
-- 電子車検証 (car_inspection) に新しく入った車両を、車両整備の画面で追う。追う対象の車両は
-- 毎回 car_inspection から求める (ここに写しを持たない)。この表の行は印を付けたときだけ作る。
--   accepted_at / accepted_by: 受付完了 = 書類がそろった日時と、付けた人 (メール)
--   excluded_at / excluded_by: 追跡から外した日時と、外した人 (メール)
-- 2 つの印は別々 (外しても受付完了の日時は消さない)。NULL は印なし。
-- car_id は車検証の "CarId"。car_inspection は車検証 1 枚ごとの履歴表で (tenant_id, "CarId") が
-- 一意でないため、外部キーは付けられない (147 の冒頭と同じ理由)。
-- alc_api_rt へは 158 の ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.maintenance_new_vehicles (
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id),
    car_id TEXT NOT NULL,
    accepted_at TIMESTAMPTZ,
    accepted_by TEXT,
    excluded_at TIMESTAMPTZ,
    excluded_by TEXT,
    PRIMARY KEY (tenant_id, car_id)
);

ALTER TABLE alc_api.maintenance_new_vehicles ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation ON alc_api.maintenance_new_vehicles
    FOR ALL USING (tenant_id = current_setting('app.current_tenant_id', true)::uuid)
    WITH CHECK (tenant_id = current_setting('app.current_tenant_id', true)::uuid);

GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.maintenance_new_vehicles TO alc_api_app;
