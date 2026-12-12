-- vein_enroll_reports に登録 1 回ごとの番号・1 枚ごとの採点・撮影の列を足す (足すだけ。Refs ippoan/alc-app-s3#390)
--
-- 248 は「撮影ごとの点数 (shot_results / near) は持たない (メールにだけ載る)」としたが、これを覆す。
-- 登録が失敗したときに理由を後から確かめられるようにするため (2026-12-12 ユーザー決定)。
-- 撮影はここに暗号文だけを持つ (worker が暗号化した文字列。203 の vein_auth_shots.enroll_encrypted と同じ扱い)。
-- 90 日で消すのは 248 の vein_match_events_purge のまま (行ごと消えるので、足した列も一緒に消える)。
--
-- 列を足すだけ。全部 NULL 可で、既存の行はそのまま。表の GRANT は表単位 (列指定なし)・RLS の行ポリシー・
-- purge 関数 (DELETE のみ) は直し不要。

ALTER TABLE alc_api.vein_enroll_reports
    ADD COLUMN run_id UUID NULL,
    ADD COLUMN shot_results JSONB NULL
        CHECK (shot_results IS NULL OR jsonb_typeof(shot_results) = 'array'),
    ADD COLUMN near JSONB NULL
        CHECK (near IS NULL OR jsonb_typeof(near) = 'array'),
    ADD COLUMN shots_encrypted TEXT NULL;
COMMENT ON COLUMN alc_api.vein_enroll_reports.run_id IS '登録 1 回ごとの番号 (端末で作り、端末ログの行にも載る。古い端末は送らないので NULL)';
COMMENT ON COLUMN alc_api.vein_enroll_reports.shot_results IS '1 枚ごとの採点 (JSON の配列)';
COMMENT ON COLUMN alc_api.vein_enroll_reports.near IS '他人に近かった枚 (JSON の配列)';
COMMENT ON COLUMN alc_api.vein_enroll_reports.shots_encrypted IS '失敗した登録の撮影 (worker が暗号化した文字列。暗号文だけを持つ)';

-- 送り直しで行が重ならないため (worker は ON CONFLICT DO NOTHING で使う)。run_id の無い古い報告は対象外
CREATE UNIQUE INDEX vein_enroll_reports_tenant_run_uniq
    ON alc_api.vein_enroll_reports (tenant_id, run_id) WHERE run_id IS NOT NULL;
-- その人の最近の登録を引く
CREATE INDEX vein_enroll_reports_tenant_employee_created_idx
    ON alc_api.vein_enroll_reports (tenant_id, employee_id, created_at);
