-- 運行管理者の略称 (manager_short_names) (足すだけ)
--
-- 点呼簿 (Excel) の点呼者の欄に、苗字の代わりに入れる運行管理者ごとの略称。社員 1 人に 1 つ
-- (鍵は (tenant_id, employee_id))。読み書きは alc-tenko-worker。
-- 略称は 1〜20 文字 (office_short_names (279) と同じ)。社員が消えたら一緒に消える (ON DELETE CASCADE)。
-- employees への外部キーは (tenant_id, employee_id) の複合 (172 の UNIQUE (tenant_id, id))。別のテナントの
-- 社員を指せないようにするため。
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.manager_short_names (
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    employee_id UUID NOT NULL,
    short_name TEXT NOT NULL CHECK (char_length(short_name) BETWEEN 1 AND 20),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (tenant_id, employee_id),
    FOREIGN KEY (tenant_id, employee_id) REFERENCES alc_api.employees(tenant_id, id) ON DELETE CASCADE
);

ALTER TABLE alc_api.manager_short_names ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.manager_short_names FORCE ROW LEVEL SECURITY;
CREATE POLICY manager_short_names_tenant ON alc_api.manager_short_names
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.manager_short_names TO alc_api_app;
