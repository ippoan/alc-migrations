-- 生体認証符号・体温・血圧の取扱いへの同意の記録 (足すだけ)
--
-- 点呼の告示は「識別に必要な生体認証符号等、運転者の体温及び血圧その他の個人情報の取扱いについて、あらかじめ
-- 対象者から同意を得ること」を求める。画面は指静脈の登録のたびに同意を求め、worker は同意を受けた登録ごとに
-- ここへ 1 行を足す (同意したか・いつ・どの文面に、を後から示すため)。
--
-- 記録なので足すだけで、書き換えない・消さない (alc_api_app には SELECT と INSERT だけを渡す)。
-- 文面そのものは画面に置き、ここには版 (consent_version) だけを持つ。
-- RLS は vein_device_exclusions (223) と同じ形 (テナントで分ける)。

CREATE TABLE alc_api.biometric_consents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    employee_id UUID NOT NULL,
    -- 同意した文面の版 (画面が持つ)
    consent_version TEXT NOT NULL
        CONSTRAINT biometric_consents_consent_version_check CHECK (char_length(consent_version) BETWEEN 1 AND 32),
    agreed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    -- 同意した端末 (X-Device-Id と同じ値。端末の鍵でない要求は NULL)
    device_id TEXT
        CONSTRAINT biometric_consents_device_id_check CHECK (device_id IS NULL OR char_length(device_id) BETWEEN 1 AND 64),
    CONSTRAINT biometric_consents_employee_id_fkey FOREIGN KEY (tenant_id, employee_id)
        REFERENCES alc_api.employees (tenant_id, id) ON DELETE CASCADE
);

CREATE INDEX biometric_consents_employee_idx
    ON alc_api.biometric_consents (tenant_id, employee_id, agreed_at DESC);

ALTER TABLE alc_api.biometric_consents ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.biometric_consents FORCE ROW LEVEL SECURITY;
CREATE POLICY biometric_consents_tenant ON alc_api.biometric_consents
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない (忘れると本番で 502)
GRANT SELECT, INSERT ON alc_api.biometric_consents TO alc_api_app;
