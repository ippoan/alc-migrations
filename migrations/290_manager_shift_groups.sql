-- 運行管理者のシフトのグループ (manager_shift_groups) と、シフトのグループ (manager_shifts.group_id) (足すだけ)
--
-- 点呼の営業所 (tenko_offices) ごとに「平日 = A〜D」「土日 = E・F」のようなシフトのグループを作り、
-- カレンダーで日ごとにどのグループを使うかを選ぶ。読み書きは alc-tenko-worker。
--
-- manager_shift_groups:
--   * 名前は 1〜20 文字 (manager_shifts (288) と同じ)
--   * 消すのは論理削除 (deleted_at)。過去の勤務割がグループを失わないようにするため
--   * 営業所が消えたら一緒に消える (ON DELETE CASCADE)
-- manager_shifts.group_id:
--   * NULL = グループなし。既存のシフトは NULL (グループなし) のまま。backfill はしない
--     (manager_shifts は FORCE ROW LEVEL SECURITY なので、テナントを設定しない migration のロールの
--     UPDATE はポリシーに弾かれて 0 行になる)
--   * 外部キーは (tenant_id, office_id, group_id) の複合で、シフトとグループの営業所の食い違いを DB で止める
--     (MATCH SIMPLE なので group_id が NULL の行は通る)
--   * ON DELETE は付けない。グループは論理削除で、物理削除は営業所ごとの CASCADE だけ
--     (そのときシフトも同じ CASCADE で消える)
-- 日ごとのグループを覚える表は作らない。その日のグループは、その日の勤務割 (manager_duty_roster) の行が
-- 指すシフトの group_id から決まる。
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.manager_shift_groups (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    office_id UUID NOT NULL,
    name TEXT NOT NULL CHECK (char_length(name) BETWEEN 1 AND 20),
    sort_order INTEGER NOT NULL DEFAULT 0,
    deleted_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (tenant_id, id),
    UNIQUE (tenant_id, office_id, id),
    FOREIGN KEY (tenant_id, office_id) REFERENCES alc_api.tenko_offices(tenant_id, id) ON DELETE CASCADE
);
CREATE INDEX manager_shift_groups_office_idx ON alc_api.manager_shift_groups (tenant_id, office_id);

ALTER TABLE alc_api.manager_shift_groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.manager_shift_groups FORCE ROW LEVEL SECURITY;
CREATE POLICY manager_shift_groups_tenant ON alc_api.manager_shift_groups
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.manager_shift_groups TO alc_api_app;

ALTER TABLE alc_api.manager_shifts ADD COLUMN group_id UUID;
ALTER TABLE alc_api.manager_shifts ADD CONSTRAINT manager_shifts_group_fk
    FOREIGN KEY (tenant_id, office_id, group_id) REFERENCES alc_api.manager_shift_groups (tenant_id, office_id, id);
