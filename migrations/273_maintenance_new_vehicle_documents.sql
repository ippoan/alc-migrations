-- 新しく登録された車両の記入済み書類 (PDF) と、手続きの終了の印 (足すだけ)
--
-- finished_at / finished_by: 書類を取り込んで手続きを終えた日時と、した人 (メール)。受付完了・除外 (269) とは別の印で、NULL は印なし。
--
-- maintenance_new_vehicle_documents: 取り込んだ PDF 1 つ = 1 行。本体は R2 (storage_key) に置く。
--   car_id: 車検証の "CarId"。NULL は、どの車両のものか決まっていない (未振り分け)。外部キーを付けられない理由は 269 と同じ
--   read_numbers: PDF から読み取った登録番号。NULL は読み取っていない (車両を選んで取り込んだ) か、読み取りに失敗した
--   sha256: 同じ PDF を 2 回取り込まないための鍵 (消した行は数えない)
-- alc_api_rt へは 158 の ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.maintenance_new_vehicles
    ADD COLUMN finished_at TIMESTAMPTZ,
    ADD COLUMN finished_by TEXT;

CREATE TABLE alc_api.maintenance_new_vehicle_documents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id),
    car_id TEXT,
    filename TEXT NOT NULL,
    storage_key TEXT NOT NULL,
    sha256 TEXT NOT NULL,
    read_numbers TEXT[],
    uploaded_by TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    deleted_at TIMESTAMPTZ
);

CREATE UNIQUE INDEX maintenance_new_vehicle_documents_tenant_sha256
    ON alc_api.maintenance_new_vehicle_documents (tenant_id, sha256)
    WHERE deleted_at IS NULL;

ALTER TABLE alc_api.maintenance_new_vehicle_documents ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation ON alc_api.maintenance_new_vehicle_documents
    FOR ALL USING (tenant_id = current_setting('app.current_tenant_id', true)::uuid)
    WITH CHECK (tenant_id = current_setting('app.current_tenant_id', true)::uuid);

GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.maintenance_new_vehicle_documents TO alc_api_app;
