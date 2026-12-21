-- 運行管理者の勤務割 (manager_shifts・manager_duty_roster) (足すだけ)
--
-- 点呼の営業所 (tenko_offices) ごとに、運行管理者の勤務のシフト (名前 A・B など + 始まり + 終わり) を
-- 登録し (manager_shifts)、日 × シフトに運行管理者を 1 人入れる (manager_duty_roster)。過去分も残す。
-- 読み書きは alc-tenko-worker。点呼簿 (Excel) の点呼者に使う。
--
-- manager_shifts:
--   * 終わり <= 始まりなら翌日の終わりまで (夜勤の日またぎ)。時刻の前後は CHECK しない
--   * 名前は 1〜20 文字 (manager_short_names (287) と同じ)
--   * 消すのは論理削除 (deleted_at)。過去の勤務割がシフトの名前と時刻を失わないようにするため
--   * 営業所が消えたら一緒に消える (ON DELETE CASCADE)
-- manager_duty_roster:
--   * 鍵は (tenant_id, shift_id, duty_date) で、日 × シフトに 1 人
--   * duty_date はシフトの始まりの日 (日本時間)
--   * シフト・社員が消えたら一緒に消える (ON DELETE CASCADE)
-- 外部キーはどれも (tenant_id, …) の複合 (tenko_offices の UNIQUE (tenant_id, id) は 205、employees は 172)。
-- 別のテナントの営業所・シフト・社員を指せないようにするため。
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.manager_shifts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    office_id UUID NOT NULL,
    name TEXT NOT NULL CHECK (char_length(name) BETWEEN 1 AND 20),
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    sort_order INTEGER NOT NULL DEFAULT 0,
    deleted_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (tenant_id, id),
    FOREIGN KEY (tenant_id, office_id) REFERENCES alc_api.tenko_offices(tenant_id, id) ON DELETE CASCADE
);
CREATE INDEX manager_shifts_office_idx ON alc_api.manager_shifts (tenant_id, office_id);

ALTER TABLE alc_api.manager_shifts ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.manager_shifts FORCE ROW LEVEL SECURITY;
CREATE POLICY manager_shifts_tenant ON alc_api.manager_shifts
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.manager_shifts TO alc_api_app;

CREATE TABLE alc_api.manager_duty_roster (
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    shift_id UUID NOT NULL,
    duty_date DATE NOT NULL,
    employee_id UUID NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (tenant_id, shift_id, duty_date),
    FOREIGN KEY (tenant_id, shift_id) REFERENCES alc_api.manager_shifts(tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, employee_id) REFERENCES alc_api.employees(tenant_id, id) ON DELETE CASCADE
);
CREATE INDEX manager_duty_roster_date_idx ON alc_api.manager_duty_roster (tenant_id, duty_date);

ALTER TABLE alc_api.manager_duty_roster ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.manager_duty_roster FORCE ROW LEVEL SECURITY;
CREATE POLICY manager_duty_roster_tenant ON alc_api.manager_duty_roster
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.manager_duty_roster TO alc_api_app;
