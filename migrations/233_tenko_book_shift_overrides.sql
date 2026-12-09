-- 点呼簿の始業 (出庫)・終業 (帰庫) の上書き (足すだけ。追記だけの表。Refs ohishi-exp/nuxt-tenko-book#1)
--
-- 点呼簿 (rust-tenko-book-worker) の始業 (出庫)・終業 (帰庫) は、既定ではデジタコの値を使う。
-- 運行の後の回送などで出庫・帰庫が複数あるときは、どの運行を使うかを選ぶ (unko_no)。
-- 対面点呼で運行が無いときは、手で時刻を入れる (manual_at)。
-- unko_no と manual_at が両方 NULL の行は、既定 (デジタコの値) に戻す。両方そろう行は不可。
--
-- 効くのは (work_date, employee_id, kind) ごとの最新の行 (created_at が最大)。
-- 変えた人・前の値 (previous_label)・理由を残すため、追記だけにする (改ざん防止。220 と同じく
-- trigger で UPDATE・DELETE を拒む)。
-- AuthUser.name は分割 worker で空なので、changed_by_name は画面から送る。
--
-- 外部キーは (tenant_id, 列) の複合 (172)。employees は退職で消さない (soft delete) ので ON DELETE は付けない。
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.tenko_book_shift_overrides (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    work_date DATE NOT NULL,
    employee_id UUID NOT NULL,
    kind TEXT NOT NULL CHECK (kind IN ('start', 'end')),
    unko_no TEXT NULL CHECK (unko_no IS NULL OR btrim(unko_no) <> ''),
    manual_at TIMESTAMPTZ NULL,
    reason TEXT NOT NULL CHECK (btrim(reason) <> ''),
    previous_label TEXT NOT NULL,
    changed_by_user_id UUID NOT NULL,
    changed_by_name TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT tenko_book_shift_overrides_one_value CHECK (NOT (unko_no IS NOT NULL AND manual_at IS NOT NULL)),
    CONSTRAINT tenko_book_shift_overrides_employee_id_fkey FOREIGN KEY (tenant_id, employee_id)
        REFERENCES alc_api.employees (tenant_id, id)
);
CREATE INDEX idx_tenko_book_shift_overrides_key
    ON alc_api.tenko_book_shift_overrides (tenant_id, work_date, employee_id, kind, created_at DESC);

ALTER TABLE alc_api.tenko_book_shift_overrides ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.tenko_book_shift_overrides FORCE ROW LEVEL SECURITY;
CREATE POLICY tenko_book_shift_overrides_tenant ON alc_api.tenko_book_shift_overrides
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.tenko_book_shift_overrides TO alc_api_app;

-- 改ざん防止: 追記だけ (UPDATE / DELETE を拒む)
CREATE FUNCTION alc_api.prevent_tenko_book_shift_override_modification()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = alc_api
AS $$
BEGIN
    RAISE EXCEPTION 'tenko_book_shift_overrides cannot be modified or deleted (tamper prevention)';
END;
$$;

CREATE TRIGGER trg_prevent_tenko_book_shift_override_update
    BEFORE UPDATE ON alc_api.tenko_book_shift_overrides
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_tenko_book_shift_override_modification();

CREATE TRIGGER trg_prevent_tenko_book_shift_override_delete
    BEFORE DELETE ON alc_api.tenko_book_shift_overrides
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_tenko_book_shift_override_modification();
