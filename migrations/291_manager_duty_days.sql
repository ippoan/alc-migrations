-- 運行管理者の勤務割の日ごとのグループ (manager_duty_days) (足すだけ)
--
-- 勤務割を 2 段に分ける: まず日 (複数) にシフトのグループ (manager_shift_groups (290)) を割り当て、
-- そのあと人を割り当てる。この表は前段の「点呼の営業所 (tenko_offices) ごと・日ごとのグループ」を覚える。
-- 読み書きは alc-tenko-worker。
--
--   * 1 営業所 1 日 1 グループ (主キー (tenant_id, office_id, duty_date))。duty_date は日本時間の日
--   * 行が無い日 = グループ未定。勤務割 (manager_duty_roster) の行から推定はしない。
--     グループなし (group_id が NULL) のシフトは、グループ未定の日にだけ使う旧来の扱い
--   * backfill はしない (この表は FORCE ROW LEVEL SECURITY なので、テナントを設定しない migration の
--     ロールの INSERT はポリシーに弾かれる)
--   * group_id の外部キーは (tenant_id, office_id, group_id) の複合で、日とグループの営業所の食い違いを
--     DB で止める。ON DELETE は付けない。グループは論理削除で、物理削除は営業所ごとの CASCADE だけ
--     (そのときこの表の行も営業所の CASCADE で消える)
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.manager_duty_days (
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    office_id UUID NOT NULL,
    duty_date DATE NOT NULL,
    group_id UUID NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (tenant_id, office_id, duty_date),
    FOREIGN KEY (tenant_id, office_id) REFERENCES alc_api.tenko_offices(tenant_id, id) ON DELETE CASCADE,
    FOREIGN KEY (tenant_id, office_id, group_id) REFERENCES alc_api.manager_shift_groups(tenant_id, office_id, id)
);

ALTER TABLE alc_api.manager_duty_days ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.manager_duty_days FORCE ROW LEVEL SECURITY;
CREATE POLICY manager_duty_days_tenant ON alc_api.manager_duty_days
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.manager_duty_days TO alc_api_app;
