-- 点呼簿の空欄の乗務前・乗務後に、別の運行の点呼を手で借りる (足すだけ。追記だけの表。Refs ohishi-exp/nuxt-tenko-book#1)
--
-- 点呼簿 (rust-tenko-book-worker) で「始業点呼 → A → B → 終業点呼」のように運行を乗り換えると、
-- A の乗務後・B の乗務前が空欄になる。中継などで要るので、そこに別の運行の点呼を手で借りる
-- (tenko_record_id)。自動では借りない。
-- 効くのは (work_date, unko_no, employee_id, kind) ごとの最新の行 (created_at が最大)。
-- tenko_record_id が NULL の行は、借りるのをやめる。借りた点呼は元の行にも出たまま。
--
-- 変えた人・前の値 (previous_label)・理由を残すため、追記だけにする (改ざん防止。220・233 と同じく
-- trigger で UPDATE・DELETE を拒む)。
-- AuthUser.name は分割 worker で空なので、changed_by_name は画面から送る。
--
-- 外部キーは (tenant_id, 列) の複合 (172。tenko_records の UNIQUE (tenant_id, id) は 220)。
-- employees・tenko_records は消さないので ON DELETE は付けない。
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.tenko_book_tenko_links (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    work_date DATE NOT NULL,
    unko_no TEXT NOT NULL CHECK (btrim(unko_no) <> ''),
    employee_id UUID NOT NULL,
    kind TEXT NOT NULL CHECK (kind IN ('pre', 'post')),
    tenko_record_id UUID NULL,
    reason TEXT NOT NULL CHECK (btrim(reason) <> ''),
    previous_label TEXT NOT NULL,
    changed_by_user_id UUID NOT NULL,
    changed_by_name TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT tenko_book_tenko_links_employee_id_fkey FOREIGN KEY (tenant_id, employee_id)
        REFERENCES alc_api.employees (tenant_id, id),
    CONSTRAINT tenko_book_tenko_links_tenko_record_id_fkey FOREIGN KEY (tenant_id, tenko_record_id)
        REFERENCES alc_api.tenko_records (tenant_id, id)
);
CREATE INDEX idx_tenko_book_tenko_links_key
    ON alc_api.tenko_book_tenko_links (tenant_id, work_date, unko_no, employee_id, kind, created_at DESC);

ALTER TABLE alc_api.tenko_book_tenko_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.tenko_book_tenko_links FORCE ROW LEVEL SECURITY;
CREATE POLICY tenko_book_tenko_links_tenant ON alc_api.tenko_book_tenko_links
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.tenko_book_tenko_links TO alc_api_app;

-- 改ざん防止: 追記だけ (UPDATE / DELETE を拒む)
CREATE FUNCTION alc_api.prevent_tenko_book_tenko_link_modification()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = alc_api
AS $$
BEGIN
    RAISE EXCEPTION 'tenko_book_tenko_links cannot be modified or deleted (tamper prevention)';
END;
$$;

CREATE TRIGGER trg_prevent_tenko_book_tenko_link_update
    BEFORE UPDATE ON alc_api.tenko_book_tenko_links
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_tenko_book_tenko_link_modification();

CREATE TRIGGER trg_prevent_tenko_book_tenko_link_delete
    BEFORE DELETE ON alc_api.tenko_book_tenko_links
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_tenko_book_tenko_link_modification();
