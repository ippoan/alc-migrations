-- 点呼簿 (Excel) の振り分けの実行の記録を、点呼の営業所ごとに残す (tenko_sheet_office_runs) (足すだけ)
--
-- 295 の tenko_sheet_runs は 1 会社 (テナント) 1 日 1 行で、2 つの事業者の点呼簿を別々に片づけると、片方の件数で上書きされる。
-- 点呼簿のファイルごとに選んだ営業所 (tenko_offices) で分ける。読み書きは alc-tenko-worker。
--
--   * 1 営業所 1 日 1 行 (主キー (tenant_id, office_id, sheet_date))。sheet_date は点呼簿の日付 (日本時間の日)
--   * ran_at・auto_count・undecided_count は 295 と同じ (件数はその営業所の点呼簿の表の分だけ)
--   * unknown_count: 車両が分からず、どの営業所の表にも入らない「要確認」の件数 (実行した画面での全体の件数)
--   * 295 の表は、worker と画面が移った後に別の migration で消す (今日できた物で、移し替えはしない)
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.tenko_sheet_office_runs (
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    office_id UUID NOT NULL,
    sheet_date DATE NOT NULL,
    ran_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    auto_count INTEGER NOT NULL CHECK (auto_count >= 0),
    undecided_count INTEGER NOT NULL CHECK (undecided_count >= 0),
    unknown_count INTEGER NOT NULL CHECK (unknown_count >= 0),
    PRIMARY KEY (tenant_id, office_id, sheet_date),
    FOREIGN KEY (tenant_id, office_id) REFERENCES alc_api.tenko_offices(tenant_id, id) ON DELETE CASCADE
);

ALTER TABLE alc_api.tenko_sheet_office_runs ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.tenko_sheet_office_runs FORCE ROW LEVEL SECURITY;
CREATE POLICY tenko_sheet_office_runs_tenant ON alc_api.tenko_sheet_office_runs
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.tenko_sheet_office_runs TO alc_api_app;
