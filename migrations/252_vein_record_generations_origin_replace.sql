-- vein_record_generations.origin に 'replace' を足す (広げるだけ。Refs ippoan/alc-app-s3#390)
--
-- 'replace' = 診断で見つけた弱い 1 枚を、診断の撮影で置き換えた世代。
-- 人が根拠を見て押す 1 回きりの操作で、登録と同じ判定を通す。
-- 2026-11-10 に止めた「照合のたびの自動の入れ替え」とは別物。
--
-- 243 の CHECK を付け直すだけ (243 以降にこの制約を変えた migration は無い)。
-- 既存の行は全部新しい制約を満たす。列・データ・RLS・GRANT は変えない。

ALTER TABLE alc_api.vein_record_generations
    DROP CONSTRAINT vein_record_generations_origin_check,
    ADD CONSTRAINT vein_record_generations_origin_check
        CHECK (origin IN ('register', 'add_finger', 'grow', 'migrated', 'replace'));
