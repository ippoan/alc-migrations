-- 点呼簿 (Excel) の振り分けの、日ごとの最後の実行の記録 (tenko_sheet_runs) (足すだけ)
--
-- alc-app の点呼簿の画面が、その日の電話・測定を振り分けるたびに 1 行を上書きする。実行していない日の警告と、
-- 13 時の LINE WORKS の知らせ (alc-tenko-worker) に使う。読み書きは alc-tenko-worker。
--
--   * 1 会社 1 日 1 行 (主キー (tenant_id, sheet_date))。sheet_date は点呼簿の日付 (日本時間の日)
--   * ran_at: 最後に振り分けた時刻。その日が終わる前の時刻なら、その後の電話はまだ振り分けていない
--   * auto_count: 自動で印を付けた件数 / undecided_count: 決められずに残った「要確認」の件数
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.tenko_sheet_runs (
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    sheet_date DATE NOT NULL,
    ran_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    auto_count INTEGER NOT NULL CHECK (auto_count >= 0),
    undecided_count INTEGER NOT NULL CHECK (undecided_count >= 0),
    PRIMARY KEY (tenant_id, sheet_date)
);

ALTER TABLE alc_api.tenko_sheet_runs ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.tenko_sheet_runs FORCE ROW LEVEL SECURITY;
CREATE POLICY tenko_sheet_runs_tenant ON alc_api.tenko_sheet_runs
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.tenko_sheet_runs TO alc_api_app;
