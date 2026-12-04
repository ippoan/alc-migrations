-- 同意の記録の「同意がまだの人」から外す社員 (足すだけ。Refs ippoan/alc-app#785)
--
-- 運行管理者の画面の「同意の記録」は、同意の行 (biometric_consents。226) が 1 つも無い在籍の社員を
-- 「同意がまだの人」として並べる。社員番号の無い行や試験用の社員など、同意を取らなくてよい人を
-- 管理者が行ごとに外せるよう、外した社員をここに 1 行ずつ置く (全管理者で共有)。戻すときは行を消す。
--
-- RLS・権限は biometric_consents (226) と同じ形 (テナントで分ける)。alc_api_app には SELECT・INSERT・DELETE を渡す。

CREATE TABLE alc_api.biometric_consent_exclusions (
    tenant_id UUID NOT NULL,
    employee_id UUID NOT NULL,
    excluded_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    -- 外した管理者のログインの user_id (社員 ID ではない)
    excluded_by UUID,
    PRIMARY KEY (tenant_id, employee_id),
    CONSTRAINT biometric_consent_exclusions_employee_id_fkey FOREIGN KEY (tenant_id, employee_id)
        REFERENCES alc_api.employees (tenant_id, id) ON DELETE CASCADE
);

ALTER TABLE alc_api.biometric_consent_exclusions ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.biometric_consent_exclusions FORCE ROW LEVEL SECURITY;
CREATE POLICY biometric_consent_exclusions_tenant ON alc_api.biometric_consent_exclusions
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない (忘れると本番で 502)
GRANT SELECT, INSERT, DELETE ON alc_api.biometric_consent_exclusions TO alc_api_app;
