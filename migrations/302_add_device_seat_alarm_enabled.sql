-- 席の警報を受ける携帯かどうかの印 (Refs ippoan/alc-app#1340)。
--
-- 管理者の画面で携帯ごとに入れる。既定は false (入れるまで鳴らない)。
-- 端末は読まない印なので、get_device_settings_by_id の戻り値には足さない。
ALTER TABLE alc_api.devices ADD COLUMN seat_alarm_enabled BOOLEAN NOT NULL DEFAULT false;
