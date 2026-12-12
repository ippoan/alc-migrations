-- 指静脈の登録 1 回ごとの結果 (足すだけ。Refs ippoan/alc-app#953)
--
-- 登録の結果 (alc-vein-worker の POST /vein/enroll-reports) は今までメールを送るだけで保存していなかった。
-- 管理画面で登録の履歴を見るために、worker が報告 1 件ごとに 1 行書き、GET /vein/auth-log で読む。
-- 生体データ・撮影ごとの点数 (shot_results / near) は持たない (メールにだけ載る)。件数と結果だけ。
-- 90 日で消す (worker の定時実行が呼ぶ vein_match_events_purge に、この表の掃除を足す)。
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない (忘れると本番で 502)。
-- alc_api_rt へは 158 の ALTER DEFAULT PRIVILEGES で付くので書かない。
-- 乗務員の列に外部キーを付けない: 239 と同じく、乗務員を消しても登録の記録は 90 日の間は残す
-- (履歴の名前は引けなくなるだけ)。

-- 1. 登録の報告 1 件 = 1 行
--    ENABLE のみで FORCE は付けない: vein_match_events_purge (SECURITY DEFINER) が所有者として
--    テナントをまたいで古い行を消すため (239 の vein_match_events と同じ)。実行用ロール alc_api_rt は非所有者なので RLS は効く。
CREATE TABLE alc_api.vein_enroll_reports (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    -- 報告した端末 (端末の token の sub。vein_match_events.device_id と同じもの)。管理者の token で来た報告は NULL
    device_id TEXT NULL,
    -- 登録した乗務員
    employee_id UUID NOT NULL,
    -- 登録の成否
    result TEXT NOT NULL CHECK (result IN ('success', 'failure')),
    -- 失敗の理由 (短い文字列。64 文字まで)
    reason TEXT NULL CHECK (char_length(reason) <= 64),
    -- 撮った枚数、残した枚数、採点の線 (端末の設定。A / C) (撮る前に止まった報告は NULL)
    shots INT NULL,
    kept INT NULL,
    line TEXT NULL,
    -- 成功の後の扱い (端末が送る値。失敗は NULL)
    outcome TEXT NULL CHECK (outcome IN ('pending', 'auto_approved', 'device_pending')),
    -- 比べる相手から外した人数 (開始時の検査の前に止まった報告は NULL)
    others_skipped INT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX vein_enroll_reports_tenant_created_idx ON alc_api.vein_enroll_reports (tenant_id, created_at);

ALTER TABLE alc_api.vein_enroll_reports ENABLE ROW LEVEL SECURITY;
CREATE POLICY vein_enroll_reports_tenant ON alc_api.vein_enroll_reports
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.vein_enroll_reports TO alc_api_app;

-- 2. 90 日より古い行を消す関数に、この表を足す (新しい関数は作らない。worker の定時実行は変えない)
--    239 と同じ形: SECURITY DEFINER + search_path 固定、動的 SQL なし、PUBLIC から REVOKE。
--    消した行数 (3 表の合計) を返す。
CREATE OR REPLACE FUNCTION alc_api.vein_match_events_purge()
RETURNS BIGINT
LANGUAGE sql SECURITY DEFINER SET search_path = alc_api AS $$
    WITH a AS (
        DELETE FROM alc_api.vein_match_events
         WHERE created_at < now() - interval '90 days'
        RETURNING 1
    ), b AS (
        DELETE FROM alc_api.vein_study_check_events
         WHERE created_at < now() - interval '90 days'
        RETURNING 1
    ), c AS (
        DELETE FROM alc_api.vein_enroll_reports
         WHERE created_at < now() - interval '90 days'
        RETURNING 1
    )
    SELECT (SELECT count(*) FROM a) + (SELECT count(*) FROM b) + (SELECT count(*) FROM c);
$$;
REVOKE ALL ON FUNCTION alc_api.vein_match_events_purge() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION alc_api.vein_match_events_purge() TO alc_api_app, alc_api_rt;
