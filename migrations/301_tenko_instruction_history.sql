-- 遠隔点呼の指示事項の登録の履歴を足す (足すだけ)
-- Refs ippoan/alc-app#1317
--
-- 300 の登録 (全員に共通の tenko_settings.remote_instruction・乗務員ごとの tenko_employee_instructions) は、変更・削除すると
-- 前の文が残らない。登録した文 1 つにつき 1 行を持ち、変更・削除のときに終わりを書く。読み書きは alc-tenko-worker。
--
--   * entry_id: 乗務員ごとの登録の id (変更すると登録の id が新しくなるので、前の文と後の文は別の行)。共通の文は NULL。
--     登録の行は消えるので外部キーは張らない。「1 回だけ」を使った時刻は、残っている登録の行 (used_at) から読む
--   * created_at: 登録した時刻。履歴を取り始める前に登録した共通の文は分からないので NULL
--   * created_by_name・ended_by_name: 操作した人の氏名の写し (席の鍵なら、その席に登録されている運行管理者。分からなければ NULL)
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.tenko_instruction_history (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    entry_id UUID NULL,
    employee_id UUID NULL,
    instruction TEXT NOT NULL,
    mode TEXT NULL CHECK (mode IN ('once', 'period', 'until_deleted')),
    starts_on DATE NULL,
    ends_on DATE NULL,
    created_at TIMESTAMPTZ NULL,
    created_by_name TEXT NULL,
    ended_at TIMESTAMPTZ NULL,
    ended_reason TEXT NULL CHECK (ended_reason IN ('changed', 'deleted')),
    ended_by_name TEXT NULL,
    CONSTRAINT tenko_instruction_history_entry_key UNIQUE (tenant_id, entry_id),
    CONSTRAINT tenko_instruction_history_target CHECK (
        (entry_id IS NULL) = (employee_id IS NULL) AND (entry_id IS NULL) = (mode IS NULL)),
    CONSTRAINT tenko_instruction_history_ended CHECK ((ended_at IS NULL) = (ended_reason IS NULL)),
    FOREIGN KEY (tenant_id, employee_id) REFERENCES alc_api.employees(tenant_id, id) ON DELETE CASCADE
);

-- いま有効な共通の文は 1 つだけ
CREATE UNIQUE INDEX tenko_instruction_history_common_open
    ON alc_api.tenko_instruction_history (tenant_id) WHERE entry_id IS NULL AND ended_at IS NULL;

ALTER TABLE alc_api.tenko_instruction_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.tenko_instruction_history FORCE ROW LEVEL SECURITY;
CREATE POLICY tenko_instruction_history_tenant ON alc_api.tenko_instruction_history
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.tenko_instruction_history TO alc_api_app;

COMMENT ON TABLE alc_api.tenko_instruction_history IS
    '遠隔点呼の指示事項の登録の履歴 (登録した文 1 つにつき 1 行。変更・削除で終わりを書く)';
