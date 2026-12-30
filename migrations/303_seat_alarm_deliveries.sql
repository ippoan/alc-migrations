-- 席の警報を携帯へ送った記録 seat_alarm_deliveries (足すだけ)
-- Refs ippoan/alc-app#1340
--
-- 携帯 1 台に 1 回送るごとに 1 行。送った時刻と、携帯に届いた時刻の両方を残す。書くのは alc-devices-worker。
--
--   * id: その 1 通の番号。FCM の data (delivery_id) に入れて送り、携帯はこれを添えて「届いた」「止めた」を知らせる
--   * seat_id: 席の ID、'test' (警報を試す)、'*' (全部止める)。外部キーは張らない
--   * label: 携帯の画面に出した名前 (開始だけ)
--   * at: 携帯が開始と停止の順を決める時刻
--   * sent_at: FCM へ送る直前の時刻。sent_ok: FCM が受け付けたか (NULL = 結果を書く前に終わった)
--   * received_at: 携帯に届いた時刻 (NULL = 未着)。priority: 携帯で見た FCM の優先度
--   * stopped_at: 携帯で「止める」を押した時刻
--
-- 端末への外部キーは (tenant_id, device_id) の複合 (172)。そのため親の devices に UNIQUE (tenant_id, id) を足す
-- (id は主キーなので、違反する行は無い)。
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.devices ADD CONSTRAINT devices_tenant_id_id_key UNIQUE (tenant_id, id);

CREATE TABLE alc_api.seat_alarm_deliveries (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    device_id UUID NOT NULL,
    seat_id TEXT NOT NULL,
    label TEXT NULL,
    action TEXT NOT NULL CHECK (action IN ('start', 'stop')),
    at TIMESTAMPTZ NOT NULL,
    sent_at TIMESTAMPTZ NOT NULL,
    sent_ok BOOLEAN NULL,
    received_at TIMESTAMPTZ NULL,
    priority TEXT NULL CHECK (priority IN ('high', 'normal')),
    stopped_at TIMESTAMPTZ NULL,
    CONSTRAINT seat_alarm_deliveries_device_id_fkey FOREIGN KEY (tenant_id, device_id)
        REFERENCES alc_api.devices (tenant_id, id) ON DELETE CASCADE
);
CREATE INDEX idx_seat_alarm_deliveries_sent
    ON alc_api.seat_alarm_deliveries (tenant_id, sent_at DESC);

ALTER TABLE alc_api.seat_alarm_deliveries ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.seat_alarm_deliveries FORCE ROW LEVEL SECURITY;
CREATE POLICY seat_alarm_deliveries_tenant ON alc_api.seat_alarm_deliveries
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.seat_alarm_deliveries TO alc_api_app;

COMMENT ON TABLE alc_api.seat_alarm_deliveries IS
    '席の警報を携帯へ送った記録 (1 台に 1 回送るごとに 1 行。送った時刻と届いた時刻)';
