-- 指静脈の「その人の承認済みの登録 (vein_templates の module の記録)」を書き換える前の記録の履歴 (足すだけ。Refs ippoan/alc-app#745)
--
-- 照合に通るたびに覚えの確かめ (study-check) が、本人に合格し他の誰とも合わない件で base の記録を 6 本まで足し、
-- 管理者は base の記録から悪い本を抜ける。どちらも vein_templates.template を書き換えるので、書き換える前の記録を
-- ここへ足して残し、管理者が元に戻せるようにする (戻すときも、戻す前の記録を足す)。承認の状態は書き換えでは変えない。
-- 追記だけの表 (230 vein_device_record_history と同じ形): alc_api_app に UPDATE / DELETE を渡さず、
-- alc_api_rt (158 の既定の権限で付く) も含めて書き換え・削除は trigger で拒む。RLS は 224 と同じ形。
CREATE TABLE alc_api.vein_template_history (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    employee_id UUID NOT NULL,
    -- 何で書き換えたか: auto_filled = 照合の覚えで自動で足した (本人の承認済みの記録に合格し、他の誰とも合わない件だけ。
    -- 端末ごとの記録の自動承認と同じ線で、承認は変えない) / trimmed = 管理者が本を抜いた / restored = 管理者が元に戻した
    kind TEXT NOT NULL
        CONSTRAINT vein_template_history_kind_check CHECK (kind IN ('auto_filled', 'trimmed', 'restored')),
    -- 書き換える前の記録 (base64)
    record TEXT NOT NULL,
    -- 書き換える前の記録の版 (vein_templates.updated_at)
    record_updated_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    -- 書き換えた管理者のログインの user_id (auto_filled のときは NULL。社員 ID ではない)
    created_by_user_id UUID NULL,
    -- ON DELETE CASCADE にしない: 社員の行が消えても履歴が一緒に消える経路を作らない
    CONSTRAINT vein_template_history_employee_id_fkey FOREIGN KEY (tenant_id, employee_id)
        REFERENCES alc_api.employees (tenant_id, id)
);

CREATE INDEX vein_template_history_employee_idx
    ON alc_api.vein_template_history (tenant_id, employee_id, created_at DESC);

ALTER TABLE alc_api.vein_template_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.vein_template_history FORCE ROW LEVEL SECURITY;
CREATE POLICY vein_template_history_tenant ON alc_api.vein_template_history
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない (忘れると本番で 502)
GRANT SELECT, INSERT ON alc_api.vein_template_history TO alc_api_app;

-- 改ざん防止: 追記だけ (UPDATE / DELETE を拒む)
CREATE FUNCTION alc_api.prevent_vein_template_history_modification()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = alc_api
AS $$
BEGIN
    RAISE EXCEPTION 'vein_template_history cannot be modified or deleted (tamper prevention)';
END;
$$;

CREATE TRIGGER trg_prevent_vein_template_history_update
    BEFORE UPDATE ON alc_api.vein_template_history
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_vein_template_history_modification();

CREATE TRIGGER trg_prevent_vein_template_history_delete
    BEFORE DELETE ON alc_api.vein_template_history
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_vein_template_history_modification();
