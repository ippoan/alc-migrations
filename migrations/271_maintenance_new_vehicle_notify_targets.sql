-- 新しく登録された車両の LINE WORKS の通知先を複数にする (足すだけ)
--
-- 270 の maintenance_new_vehicle_notify は通知先を 1 つしか持てない (列 2 本のどちらか)。宛先 1 件 = 1 行の表に移す。
-- notify_from (この日時以降に取り込んだ車両だけを知らせる) は 270 の表に残す。
-- 270 の lineworks_channel_id・notify_recipient_id は、worker がこの表へ移った後は使わない (消すのは後の contract)。
--
-- 1 行はトークルームか個人のどちらか一方 (両方は CHECK で止める)。外部キーは 270 と同じく (tenant_id, id) の複合で、別の会社の行を指せない。
-- 宛先の行が消えたら通知先からも消える。
-- alc_api_rt へは 158 の ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.maintenance_new_vehicle_notify_targets (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id),
    lineworks_channel_id UUID,
    notify_recipient_id UUID,
    CONSTRAINT maintenance_new_vehicle_notify_targets_single_destination
        CHECK (lineworks_channel_id IS NULL OR notify_recipient_id IS NULL),
    CONSTRAINT maintenance_new_vehicle_notify_targets_channel_key UNIQUE (tenant_id, lineworks_channel_id),
    CONSTRAINT maintenance_new_vehicle_notify_targets_recipient_key UNIQUE (tenant_id, notify_recipient_id),
    CONSTRAINT maintenance_new_vehicle_notify_targets_channel_fkey
        FOREIGN KEY (tenant_id, lineworks_channel_id)
        REFERENCES alc_api.lineworks_channels (tenant_id, id) ON DELETE CASCADE,
    CONSTRAINT maintenance_new_vehicle_notify_targets_recipient_fkey
        FOREIGN KEY (tenant_id, notify_recipient_id)
        REFERENCES alc_api.notify_recipients (tenant_id, id) ON DELETE CASCADE
);

ALTER TABLE alc_api.maintenance_new_vehicle_notify_targets ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation ON alc_api.maintenance_new_vehicle_notify_targets
    FOR ALL USING (tenant_id = current_setting('app.current_tenant_id', true)::uuid)
    WITH CHECK (tenant_id = current_setting('app.current_tenant_id', true)::uuid);

GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.maintenance_new_vehicle_notify_targets TO alc_api_app;

-- 270 で決めた通知先が在れば写す
INSERT INTO alc_api.maintenance_new_vehicle_notify_targets (tenant_id, lineworks_channel_id, notify_recipient_id)
SELECT tenant_id, lineworks_channel_id, notify_recipient_id
  FROM alc_api.maintenance_new_vehicle_notify
 WHERE lineworks_channel_id IS NOT NULL OR notify_recipient_id IS NOT NULL;
