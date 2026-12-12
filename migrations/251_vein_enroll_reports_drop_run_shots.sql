-- 250 で vein_enroll_reports に足した列と索引を取り除く (Refs ippoan/alc-app-s3#390)
--
-- 250 は登録の失敗の理由を後から確かめるため、登録 1 回ごとの番号・1 枚ごとの採点・撮影の列を足したが、
-- 2026-12-12 のユーザー判断で、登録の失敗の点数と撮影を保存するのをやめた (これを書く worker の変更は取りやめ)。
-- 列は空のまま一度も書かれておらず、読み書きするコードはどこにも無い。
-- 248 の「撮影ごとの点数 (shot_results / near) は持たない (メールにだけ載る)」に戻る。
--
-- 消すのは 250 で足した 4 列と 2 索引だけ。列の CHECK は列と一緒に消える。
-- 表の GRANT は表単位・RLS の行ポリシー・purge 関数はこれらの列を参照しないので直し不要。

DROP INDEX alc_api.vein_enroll_reports_tenant_run_uniq;
DROP INDEX alc_api.vein_enroll_reports_tenant_employee_created_idx;

ALTER TABLE alc_api.vein_enroll_reports
    DROP COLUMN run_id,
    DROP COLUMN shot_results,
    DROP COLUMN near,
    DROP COLUMN shots_encrypted;
