-- 機器故障の記録 (equipment_failures) の種類に「印刷のエラー」(printer_error) を足す
--
-- 通常点呼の画面の自動印刷が失敗したら、機器故障として記録し、通知メールの「機器故障」の宛先へ送る。
-- 既存の 8 種はそのまま。既存の行は変えない。制約の作り直しだけ (286 と同じ形)。
-- 021 の CHECK は名前を付けていないので、DB の既定の名前 (equipment_failures_failure_type_check)。
-- 名前が違えば古い制約が残って printer_error を弾くので、IF EXISTS は付けずに落とす。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.equipment_failures DROP CONSTRAINT equipment_failures_failure_type_check;
ALTER TABLE alc_api.equipment_failures ADD CONSTRAINT equipment_failures_failure_type_check
    CHECK (failure_type IN (
        'face_recognition_error',
        'measurement_recording_failed',
        'kiosk_offline',
        'database_sync_error',
        'webhook_delivery_failed',
        'session_state_error',
        'photo_storage_error',
        'manual_report',
        'printer_error'
    ));
