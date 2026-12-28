-- 遠隔点呼で始めた業務前の点呼の指示事項を、点呼受付で登録して点呼に残す (足すだけ)
-- Refs ippoan/alc-app#1317
--
-- 遠隔点呼は予定と結び付けないので、予定の指示事項 (tenko_schedules.instruction) を使えず、点呼の記録の
-- 指示事項が空になっていた。登録は点呼の予定とは別に持つ (予定に入れると自動点呼の予定の一覧と予定超過の通知に出る)。
--
-- 1. tenko_settings.remote_instruction: 全員に共通の文 (会社に 1 つ。変えるまで続く)
-- 2. tenko_employee_instructions: 乗務員ごとの文。出し方 (mode) は 3 つ
--    * once          … 次の 1 回。点呼の記録ができたら used_at・used_session_id を入れ、以後は出さない
--    * period        … starts_on から ends_on まで (日本時間の日。両端を含む)
--    * until_deleted … 行を消すまで
-- 3. tenko_sessions.instruction: 点呼の開始のときに写した文 (共通と乗務員ごとの両方。無ければサーバーの既定文)。
--    運転者が見て確認した文と記録の文を同じにするため、登録を後から変えても始まった点呼の文は変わらない。
--    instruction_once_ids は写した「1 回だけ」の登録の id (記録ができたときに使い終わりにする相手)。
--
-- 読み書きは alc-tenko-worker (登録) と alc-measurements-worker (点呼)。
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.tenko_settings
    ADD COLUMN remote_instruction TEXT NULL;

COMMENT ON COLUMN alc_api.tenko_settings.remote_instruction IS
    '遠隔点呼で始める業務前の点呼の指示事項のうち全員に共通の文 (点呼受付で登録する)。NULL または空は未登録';

CREATE TABLE alc_api.tenko_employee_instructions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    employee_id UUID NOT NULL,
    instruction TEXT NOT NULL CHECK (btrim(instruction) <> ''),
    mode TEXT NOT NULL CHECK (mode IN ('once', 'period', 'until_deleted')),
    starts_on DATE NULL,
    ends_on DATE NULL,
    used_at TIMESTAMPTZ NULL,
    used_session_id UUID NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT tenko_employee_instructions_period CHECK (
        CASE WHEN mode = 'period' THEN starts_on IS NOT NULL AND ends_on IS NOT NULL AND starts_on <= ends_on
             ELSE starts_on IS NULL AND ends_on IS NULL END),
    FOREIGN KEY (tenant_id, employee_id) REFERENCES alc_api.employees(tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, used_session_id) REFERENCES alc_api.tenko_sessions(tenant_id, id)
        ON DELETE SET NULL (used_session_id)
);

CREATE INDEX tenko_employee_instructions_employee
    ON alc_api.tenko_employee_instructions (tenant_id, employee_id) WHERE used_at IS NULL;

ALTER TABLE alc_api.tenko_employee_instructions ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.tenko_employee_instructions FORCE ROW LEVEL SECURITY;
CREATE POLICY tenko_employee_instructions_tenant ON alc_api.tenko_employee_instructions
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.tenko_employee_instructions TO alc_api_app;

COMMENT ON TABLE alc_api.tenko_employee_instructions IS
    '遠隔点呼で始める業務前の点呼の指示事項のうち乗務員ごとの文。共通の文 (tenko_settings.remote_instruction) と一緒に出す';

ALTER TABLE alc_api.tenko_sessions
    ADD COLUMN instruction TEXT NULL,
    ADD COLUMN instruction_once_ids UUID[] NULL;

COMMENT ON COLUMN alc_api.tenko_sessions.instruction IS
    '予定と結び付かない点呼 (遠隔点呼で始めた業務前) の指示事項。開始のときに登録した文か既定文を写す。予定のある点呼は NULL (予定の指示事項を使う)';
COMMENT ON COLUMN alc_api.tenko_sessions.instruction_once_ids IS
    'instruction に写した「1 回だけ」の登録 (tenko_employee_instructions.id)。点呼の記録ができたときに使い終わりにする';
