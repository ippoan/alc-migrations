-- 新しく登録された車両の LINE WORKS の通知 (足すだけ)
--
-- 1. maintenance_new_vehicle_notify: 会社ごとの通知先 (1 行)。トークルーム (lineworks_channels) か
--    個人 (notify_recipients) のどちらか一方。どちらも NULL = 送らない。
--    notify_from: この日時以降に車検証を取り込んだ車両だけを知らせる。通知先を決めたときに、既に在る車両を
--    一斉に送らないため。
-- 2. maintenance_new_vehicles.notified_at: 知らせた日時。NULL の車両だけを送る (二重に送らないため)。
--
-- 送信の口 (alc-lineworks-worker) は宛先の行の id から会社を引くので、別の会社の行の id を保存できると
-- そちらへ届いてしまう。外部キーを (tenant_id, id) の複合にして DB で止める (172 と同じ形)。
-- そのため親の 2 表に UNIQUE (tenant_id, id) を足す (id は主キーなので、違反する行は無い)。
-- alc_api_rt へは 158 の ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.lineworks_channels
    ADD CONSTRAINT lineworks_channels_tenant_id_id_key UNIQUE (tenant_id, id);
ALTER TABLE alc_api.notify_recipients
    ADD CONSTRAINT notify_recipients_tenant_id_id_key UNIQUE (tenant_id, id);

CREATE TABLE alc_api.maintenance_new_vehicle_notify (
    tenant_id UUID PRIMARY KEY REFERENCES alc_api.tenants(id),
    lineworks_channel_id UUID,
    notify_recipient_id UUID,
    notify_from TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT maintenance_new_vehicle_notify_single_destination
        CHECK (lineworks_channel_id IS NULL OR notify_recipient_id IS NULL),
    CONSTRAINT maintenance_new_vehicle_notify_lineworks_channel_id_fkey
        FOREIGN KEY (tenant_id, lineworks_channel_id)
        REFERENCES alc_api.lineworks_channels (tenant_id, id) ON DELETE SET NULL (lineworks_channel_id),
    CONSTRAINT maintenance_new_vehicle_notify_notify_recipient_id_fkey
        FOREIGN KEY (tenant_id, notify_recipient_id)
        REFERENCES alc_api.notify_recipients (tenant_id, id) ON DELETE SET NULL (notify_recipient_id)
);

ALTER TABLE alc_api.maintenance_new_vehicle_notify ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation ON alc_api.maintenance_new_vehicle_notify
    FOR ALL USING (tenant_id = current_setting('app.current_tenant_id', true)::uuid)
    WITH CHECK (tenant_id = current_setting('app.current_tenant_id', true)::uuid);

GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.maintenance_new_vehicle_notify TO alc_api_app;

ALTER TABLE alc_api.maintenance_new_vehicles ADD COLUMN notified_at TIMESTAMPTZ;
