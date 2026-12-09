-- 過去の点呼の「場所」(点呼の営業所) を後から登録する (足すだけ。追記だけの表。Refs ohishi-exp/nuxt-tenko-book#1)
--
-- 点呼の端末が「点呼の営業所」(tenko_offices) に未登録だった間の点呼は、場所 (location) が空になる。
-- その点呼に後から場所 (office_id) を登録する。
-- tenko_records は改ざん防止で作成後に書き換えられない (015・204 の trigger) ので、記録は触らず
-- 別の表に持つ (220 tenko_record_judgments と同じ考え)。
-- 効くのは点呼 (tenko_record_id) ごとの最新の行 (created_at が最大)。office_id が NULL の行は、
-- 登録をやめる。
--
-- 変えた人・前の値 (previous_label)・理由を残すため、追記だけにする (改ざん防止。220・233・234 と
-- 同じく trigger で UPDATE・DELETE を拒む)。
-- AuthUser.name は分割 worker で空なので、changed_by_name は画面から送る。
--
-- 外部キーは (tenant_id, 列) の複合 (172。tenko_records の UNIQUE (tenant_id, id) は 220、
-- tenko_offices の UNIQUE (tenant_id, id) は 205)。
-- ON DELETE は付けない (営業所を消すときに行が残っていれば拒まれる = 気付ける)。
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.tenko_record_locations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    tenko_record_id UUID NOT NULL,
    office_id UUID NULL,
    reason TEXT NOT NULL CHECK (btrim(reason) <> ''),
    previous_label TEXT NOT NULL,
    changed_by_user_id UUID NOT NULL,
    changed_by_name TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT tenko_record_locations_tenko_record_id_fkey FOREIGN KEY (tenant_id, tenko_record_id)
        REFERENCES alc_api.tenko_records (tenant_id, id),
    CONSTRAINT tenko_record_locations_office_id_fkey FOREIGN KEY (tenant_id, office_id)
        REFERENCES alc_api.tenko_offices (tenant_id, id)
);
CREATE INDEX idx_tenko_record_locations_key
    ON alc_api.tenko_record_locations (tenant_id, tenko_record_id, created_at DESC);

ALTER TABLE alc_api.tenko_record_locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.tenko_record_locations FORCE ROW LEVEL SECURITY;
CREATE POLICY tenko_record_locations_tenant ON alc_api.tenko_record_locations
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.tenko_record_locations TO alc_api_app;

-- 改ざん防止: 追記だけ (UPDATE / DELETE を拒む)
CREATE FUNCTION alc_api.prevent_tenko_record_location_modification()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = alc_api
AS $$
BEGIN
    RAISE EXCEPTION 'tenko_record_locations cannot be modified or deleted (tamper prevention)';
END;
$$;

CREATE TRIGGER trg_prevent_tenko_record_location_update
    BEFORE UPDATE ON alc_api.tenko_record_locations
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_tenko_record_location_modification();

CREATE TRIGGER trg_prevent_tenko_record_location_delete
    BEFORE DELETE ON alc_api.tenko_record_locations
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_tenko_record_location_modification();
