-- 指静脈の照合 1 回ごとの結果と、覚え (学習) の確かめ 1 回ごとの結果 (足すだけ。Refs ippoan/alc-app#813)
--
-- 毎朝の指静脈の日報 (alc-vein-worker) で、端末ごと・人ごとの照合の成否と不一致の型、覚えの掃除の結果を
-- メールだけで分析できるようにする。今までサーバーに届いていたのは当たった回の認証ログ (vein_auth_shots) だけで、
-- 不一致の回数・静脈の層が候補を出さなかった回 (FV=0)・覚えに書かれた枠は端末のログ (R2) にしか無かった。
-- どちらの表も生体データ (記録・撮影) は持たない。モジュールが出した番号・点数・撮影の明るさの値だけ。
-- 90 日で消す (worker の定時実行が vein_match_events_purge を呼ぶ)。
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない (忘れると本番で 502)。
-- alc_api_rt へは 158 の ALTER DEFAULT PRIVILEGES で付くので書かない。
-- 乗務員の列に外部キーを付けない: 1:N の照合では照合の時点の対応表の持ち主を端末が書くだけで、
-- 乗務員を消しても照合の記録は 90 日の間は残す (日報の名前は引けなくなるだけ)。

-- 1. モジュールの照合 1 回 = 1 行 (端末が結果を受けたたびに送る)
--    ENABLE のみで FORCE は付けない: vein_match_events_purge (SECURITY DEFINER) が所有者として
--    テナントをまたいで古い行を消すため (202 の vein_auth_shots と同じ)。実行用ロール alc_api_rt は非所有者なので RLS は効く。
CREATE TABLE alc_api.vein_match_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    -- 照合した端末 (端末の token の sub。vein_auth_shots.device_id と同じもの)
    device_id TEXT NOT NULL,
    -- 端末のファームの版 (分からなければ NULL)
    firmware TEXT NULL,
    -- 照合の形: 本人が決まっている 1:1 (verify) / 決まっていない 1:N (identify)
    mode TEXT NOT NULL CHECK (mode IN ('verify', 'identify')),
    -- 1:1 で照合の前に決まっていた本人 (1:N は NULL)
    expected_employee_id UUID NULL,
    -- モジュールの判定 (ファームが不一致に判定し直した回は NOMATCH)。照合が終わらなかった回は ERROR
    result TEXT NOT NULL CHECK (result IN ('IDENTIFIED', 'NOMATCH', 'ERROR')),
    -- 当たった枠と、照合の時点の対応表でのその枠の持ち主 (不一致は NULL)
    slot INT NULL,
    slot_employee_id UUID NULL,
    -- 結果の行の項目 (VIA= / RULE= / SCORE= / TH= / THS= / FV= / FP= / FVSCORE=)。古いファームは出さないので NULL。
    -- fv_slot = 0 は静脈の層が候補を出さなかった回 (FV=0)
    via TEXT NULL CHECK (via IN ('FV', 'FP')),
    rule TEXT NULL,
    score INT NULL,
    threshold INT NULL,
    thresholds INT[] NULL,
    fv_slot INT NULL,
    fp_slot INT NULL,
    fv_score INT NULL,
    -- モジュールが照合の撮影を覚えに書いた枠 (MATCHLOG の 1:N-><規則>:<id>。不一致の回にも入る)
    learned_slot INT NULL,
    -- 撮影の明るさ (VEIN CAPLOG): 最後の撮影の Gray と Ir、撮影の枚数、特徴データを作った値 (XG_Create の 2 番目)
    gray INT NULL,
    ir INT NULL,
    frames INT NULL,
    xg INT NULL,
    -- モジュールの照合にかかった時間 (MATCHLOG の Ident3、ミリ秒)
    ident_ms INT NULL,
    -- ERROR の理由 (短い文字列)
    error TEXT NULL,
    -- 端末で結果を受けた時刻
    captured_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX vein_match_events_tenant_captured_idx ON alc_api.vein_match_events (tenant_id, captured_at);

ALTER TABLE alc_api.vein_match_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY vein_match_events_tenant ON alc_api.vein_match_events
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.vein_match_events TO alc_api_app;

-- 2. 覚えの確かめ 1 回 = 1 行 (worker の study-check が判定したたびに書く)
--    件数だけを持つ (各件の中身・digest は持たない)
CREATE TABLE alc_api.vein_study_check_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    -- 確かめを頼んだ端末 (X-Device-Id)
    device_id TEXT NOT NULL,
    -- 確かめた枠 (端末が送る。古い画面は送らないので NULL) と、その枠の持ち主
    slot INT NULL,
    employee_id UUID NOT NULL,
    -- 照合の後の手入れ・管理者の「合わない覚えを消す」(keep = true) か、確かめるだけ (false)
    keep BOOLEAN NOT NULL,
    -- 覚えの件数、持ち主の指として残せる件 (持ち主に合格し他の誰とも合わない)、持ち主に合格しない件、他の人とも合う件
    learned INT NOT NULL,
    passed INT NOT NULL,
    owner_failed INT NOT NULL,
    others_matched INT NOT NULL,
    -- keep のとき、端末の履歴から組んで返した件数 (返さなければ NULL)
    kept INT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX vein_study_check_events_tenant_created_idx ON alc_api.vein_study_check_events (tenant_id, created_at);

ALTER TABLE alc_api.vein_study_check_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY vein_study_check_events_tenant ON alc_api.vein_study_check_events
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.vein_study_check_events TO alc_api_app;

-- 3. 90 日より古い行を消す (alc-vein-worker の定時実行。テナントの指定なし)
--    202 の vein_auth_shots_purge と同じ形: SECURITY DEFINER + search_path 固定、動的 SQL なし、PUBLIC から REVOKE。
--    消した行数 (2 表の合計) を返す。
CREATE FUNCTION alc_api.vein_match_events_purge()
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
    )
    SELECT (SELECT count(*) FROM a) + (SELECT count(*) FROM b);
$$;
REVOKE ALL ON FUNCTION alc_api.vein_match_events_purge() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION alc_api.vein_match_events_purge() TO alc_api_app, alc_api_rt;
