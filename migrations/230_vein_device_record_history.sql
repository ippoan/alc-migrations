-- 端末に配る指静脈の記録を入れ替える前の記録と、送られてきた覚え込みの記録の履歴 (足すだけ。Refs ippoan/alc-app#817)
--
-- モジュールの覚え (学習記録) から本人と確かめた件を選び、端末の記録 (vein_device_records) を入れ替える。
-- vein_device_records は上書き (upsert) なので前の記録が残らない。入れ替える前に配っていた記録と、
-- 送られてきた覚え込みの記録と、そこから本人の件と選んだ 1 件ずつの記録を、ここへ足して残す。
-- 追記だけの表 (もとの記録もずっと保存する): alc_api_app に UPDATE / DELETE を渡さず、
-- alc_api_rt (158 の既定の権限で付く) も含めて書き換え・削除は trigger で拒む (tenko_identity_events (221) と同じ形)。
-- RLS は vein_record_trims (224) と同じ形 (テナントで分ける)。
-- alc_api_rt へは 158 の ALTER DEFAULT PRIVILEGES で付くので書かない。
CREATE TABLE alc_api.vein_device_record_history (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    employee_id UUID NOT NULL,
    -- 記録を配る端末 (X-Device-Id と同じ値)
    device_id TEXT NOT NULL
        CONSTRAINT vein_device_record_history_device_id_check CHECK (char_length(device_id) BETWEEN 1 AND 64),
    -- previous = 入れ替える前に配っていた記録 / study = 送られてきた覚え込みの記録 /
    -- accepted = サーバーが本人の件と選んだ覚えの 1 件だけの記録 (共通の記録 vein_templates には足さず、
    -- 他の端末で一から登録するときの候補として取っておく)
    kind TEXT NOT NULL
        CONSTRAINT vein_device_record_history_kind_check CHECK (kind IN ('previous', 'study', 'accepted')),
    -- 記録 (base64)
    record TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    -- ON DELETE CASCADE にしない: 社員の行が消えても履歴が一緒に消える経路を作らない (社員は退職でも削除しない運用)
    CONSTRAINT vein_device_record_history_employee_id_fkey FOREIGN KEY (tenant_id, employee_id)
        REFERENCES alc_api.employees (tenant_id, id)
);

CREATE INDEX vein_device_record_history_employee_device_idx
    ON alc_api.vein_device_record_history (tenant_id, employee_id, device_id, created_at DESC);

ALTER TABLE alc_api.vein_device_record_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.vein_device_record_history FORCE ROW LEVEL SECURITY;
CREATE POLICY vein_device_record_history_tenant ON alc_api.vein_device_record_history
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない (忘れると本番で 502)
GRANT SELECT, INSERT ON alc_api.vein_device_record_history TO alc_api_app;

-- 改ざん防止: 追記だけ (UPDATE / DELETE を拒む)
CREATE FUNCTION alc_api.prevent_vein_device_record_history_modification()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = alc_api
AS $$
BEGIN
    RAISE EXCEPTION 'vein_device_record_history cannot be modified or deleted (tamper prevention)';
END;
$$;

CREATE TRIGGER trg_prevent_vein_device_record_history_update
    BEFORE UPDATE ON alc_api.vein_device_record_history
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_vein_device_record_history_modification();

CREATE TRIGGER trg_prevent_vein_device_record_history_delete
    BEFORE DELETE ON alc_api.vein_device_record_history
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_vein_device_record_history_modification();
