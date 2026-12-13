-- 顔認証の照合 1 回ごとの結果と、顔の登録 1 回ごとの結果 (足すだけ。Refs ippoan/alc-app#975)
--
-- 顔認証は画面 (alc-app) の中だけで終わり、結果がサーバーに残っていなかった。指静脈の vein_match_events /
-- vein_enroll_reports と同じく、alc-vein-worker の POST /vein/face-events が 1 回 1 行書き、
-- GET /vein/auth-log (認証の履歴) に並べ、不一致が続いたとき・登録の結果・毎朝の日報でメールする。
-- 顔認証は 1:1 だけ (カード・社員番号などで「誰として」始めてから照合する)。照合と登録を 1 表に持つ (kind)。
-- 写真は不一致 (照合が通らずに終わった回) の 1 枚だけを、worker が暗号化して持つ (DB は暗号文だけ。
-- 202 の vein_auth_shots.shot_encrypted と同じ扱い)。通った回の写真は tenko_identity_events にあるので持たない。
-- 90 日で消す (worker の定時実行が呼ぶ vein_match_events_purge に、この表の掃除を足す)。
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない (忘れると本番で 502)。
-- alc_api_rt へは 158 の ALTER DEFAULT PRIVILEGES で付くので書かない。
-- 乗務員の列に外部キーを付けない: 239 / 248 と同じく、乗務員を消しても記録は 90 日の間は残す
-- (履歴の名前は引けなくなるだけ)。乗務員がそのテナントに居ることは worker が受けるときに確かめる。

-- 1. 顔認証の照合 1 回 / 登録 1 回 = 1 行
--    ENABLE のみで FORCE は付けない: vein_match_events_purge (SECURITY DEFINER) が所有者として
--    テナントをまたいで古い行を消すため (239 の vein_match_events と同じ)。実行用ロール alc_api_rt は非所有者なので RLS は効く。
CREATE TABLE alc_api.face_auth_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    -- 送った端末 (端末の token の sub。vein_match_events.device_id と同じもの)。管理者のブラウザから来た回は NULL
    device_id TEXT NULL,
    -- 誰として始めたか (分からないまま終わった回は NULL)
    employee_id UUID NULL,
    -- 照合 (auth) / 登録 (enroll)
    kind TEXT NOT NULL CHECK (kind IN ('auth', 'enroll')),
    -- 照合は通った (match) / 通らずに終わった (nomatch。× 中止も含む)、登録は success / failure
    -- (kind との組は下の face_auth_events_kind_result)
    result TEXT NOT NULL CHECK (result IN ('match', 'nomatch', 'success', 'failure')),
    -- 通らなかった理由 (low_similarity / liveness_timeout / no_face / cancelled / camera_error / model_error。
    -- 語の検査は worker がする。語を足すたびに migration を要らなくするため、ここは長さだけ)
    reason TEXT NULL CHECK (char_length(reason) <= 32),
    -- その回でいちばん高かった一致度 (cosine。-1〜1。顔が映らないまま終わった回などは NULL)
    best_similarity REAL NULL CHECK (best_similarity BETWEEN -1 AND 1),
    -- 不一致の回の終わった時点の顔の写真 (JPEG の base64 を worker が暗号化した文字列。復号の鍵は DB に無い)
    photo_encrypted TEXT NULL,
    -- 照合を呼んだ画面の名前と URL (vein_match_events.screen / page_url と同じ形。249)
    screen TEXT NULL,
    page_url TEXT NULL,
    -- 画面で結果が出た時刻
    captured_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT face_auth_events_kind_result CHECK (
        (kind = 'auth' AND result IN ('match', 'nomatch'))
        OR (kind = 'enroll' AND result IN ('success', 'failure'))
    )
);
CREATE INDEX face_auth_events_tenant_captured_idx ON alc_api.face_auth_events (tenant_id, captured_at);
-- 登録の結果は認証の履歴に created_at で並べる (vein_enroll_reports と同じ)
CREATE INDEX face_auth_events_tenant_created_idx ON alc_api.face_auth_events (tenant_id, created_at);

ALTER TABLE alc_api.face_auth_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY face_auth_events_tenant ON alc_api.face_auth_events
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.face_auth_events TO alc_api_app;

-- 2. 90 日より古い行を消す関数に、この表を足す (新しい関数は作らない。worker の定時実行は変えない)
--    248 と同じ形: SECURITY DEFINER + search_path 固定、動的 SQL なし、PUBLIC から REVOKE。
--    消した行数 (4 表の合計) を返す。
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
    ), d AS (
        DELETE FROM alc_api.face_auth_events
         WHERE created_at < now() - interval '90 days'
        RETURNING 1
    )
    SELECT (SELECT count(*) FROM a) + (SELECT count(*) FROM b) + (SELECT count(*) FROM c)
         + (SELECT count(*) FROM d);
$$;
REVOKE ALL ON FUNCTION alc_api.vein_match_events_purge() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION alc_api.vein_match_events_purge() TO alc_api_app, alc_api_rt;
