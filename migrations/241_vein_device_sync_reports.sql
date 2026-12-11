-- 端末が指静脈の記録をモジュールの枠に書き直したことの報告 (足すだけ。Refs ippoan/alc-app#745)
--
-- 管理者の「人ごとのタブ」で、その人の記録が各端末に届いたか (サーバーが配っている版を、端末が実際に書いたか) を
-- 見るための表。端末は同期でモジュールの枠に書いたあと、記録の hash と版だけを送る。
-- 生体データ (記録そのもの) は持たない。(テナント, 端末, 乗務員) ごとに最後の 1 行だけ持ち、報告のたびに上書きする。
-- RLS・権限は vein_record_trims (224) と同じ形。

CREATE TABLE alc_api.vein_device_sync_reports (
    tenant_id UUID NOT NULL,
    -- 書いた端末 (X-Device-Id と同じ値)
    device_id TEXT NOT NULL
        CONSTRAINT vein_device_sync_reports_device_id_check CHECK (char_length(device_id) BETWEEN 1 AND 64),
    employee_id UUID NOT NULL,
    -- 書いたモジュールの枠
    slot INT NOT NULL,
    -- 書いた記録の hash (SHA-256 の先頭の 16 進。記録そのものではない)
    record_hash TEXT NOT NULL
        CONSTRAINT vein_device_sync_reports_record_hash_check CHECK (char_length(record_hash) BETWEEN 1 AND 64),
    -- 書いた記録の版 (サーバーが配った記録の updated_at)
    record_updated_at TIMESTAMPTZ NOT NULL,
    -- 端末が枠に書いた時刻 (端末の時計)
    written_at TIMESTAMPTZ NOT NULL,
    -- サーバーが報告を受けた時刻
    reported_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (tenant_id, device_id, employee_id),
    CONSTRAINT vein_device_sync_reports_employee_id_fkey FOREIGN KEY (tenant_id, employee_id)
        REFERENCES alc_api.employees (tenant_id, id) ON DELETE CASCADE
);

ALTER TABLE alc_api.vein_device_sync_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.vein_device_sync_reports FORCE ROW LEVEL SECURITY;
CREATE POLICY vein_device_sync_reports_tenant ON alc_api.vein_device_sync_reports
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない (忘れると本番で 502)
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.vein_device_sync_reports TO alc_api_app;
