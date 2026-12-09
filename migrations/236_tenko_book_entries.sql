-- 点呼簿の行の欄に手で書き足す (足すだけ。追記だけの表。Refs ohishi-exp/nuxt-tenko-book#1)
--
-- 電話点呼・他の端末での点呼、乗務員・運行状況を、点呼簿の行に手で書き足す。
-- 点呼簿の行 (row_key) は、デジタコの運行NO / 'vehicle:<vehicle_cd>' / 'ichiban:<vehicle_cd>:<driver_cd>'。
-- 欄 (slot) は crew = 乗務員 / status = 運行状況 / pre = 乗務前 / mid = 中間 / post = 乗務後。
-- 中間は 1 行に複数書けるので entry_key で分ける (ほかの欄は '')。
-- content が NULL の行は、手書きを消す。
-- 効くのは (work_date, row_key, slot, entry_key) ごとの最新の行 (created_at が最大)。
-- content の形は worker が検める (crew {name} / status {text} /
-- pre・mid・post {time, location, method, detector_used, drunk, checks, manager_name, note})。
--
-- tenko_records は改ざん防止で作成後に書き換えられない (015・204 の trigger) ので、記録は触らず
-- 別の表に持つ (220 tenko_record_judgments・235 tenko_record_locations と同じ考え)。
-- 変えた人・前の値 (previous_label)・理由を残すため、追記だけにする (改ざん防止。220・233・234・235 と
-- 同じく trigger で UPDATE・DELETE を拒む)。
-- AuthUser.name は分割 worker で空なので、changed_by_name は画面から送る。
--
-- 外部キーは tenants だけ。行の鍵は運行NO や車両のコードの文字列で、デジタコ・一番星の取り込みで
-- 差し替わる側に縛らない (206 と同じ考え)。
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.tenko_book_entries (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    work_date DATE NOT NULL,
    row_key TEXT NOT NULL CHECK (btrim(row_key) <> ''),
    slot TEXT NOT NULL CHECK (slot IN ('crew', 'status', 'pre', 'mid', 'post')),
    entry_key TEXT NOT NULL DEFAULT '',
    content JSONB NULL,
    reason TEXT NOT NULL CHECK (btrim(reason) <> ''),
    previous_label TEXT NOT NULL,
    changed_by_user_id UUID NOT NULL,
    changed_by_name TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT tenko_book_entries_entry_key_mid CHECK ((slot = 'mid') = (entry_key <> ''))
);
CREATE INDEX idx_tenko_book_entries_key
    ON alc_api.tenko_book_entries (tenant_id, work_date, row_key, slot, entry_key, created_at DESC);

ALTER TABLE alc_api.tenko_book_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.tenko_book_entries FORCE ROW LEVEL SECURITY;
CREATE POLICY tenko_book_entries_tenant ON alc_api.tenko_book_entries
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.tenko_book_entries TO alc_api_app;

-- 改ざん防止: 追記だけ (UPDATE / DELETE を拒む)
CREATE FUNCTION alc_api.prevent_tenko_book_entry_modification()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = alc_api
AS $$
BEGIN
    RAISE EXCEPTION 'tenko_book_entries cannot be modified or deleted (tamper prevention)';
END;
$$;

CREATE TRIGGER trg_prevent_tenko_book_entry_update
    BEFORE UPDATE ON alc_api.tenko_book_entries
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_tenko_book_entry_modification();

CREATE TRIGGER trg_prevent_tenko_book_entry_delete
    BEFORE DELETE ON alc_api.tenko_book_entries
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_tenko_book_entry_modification();
