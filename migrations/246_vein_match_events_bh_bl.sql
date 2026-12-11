-- vein_match_events に VEIN CAPLOG の bH= / bL= を足す (足すだけ。Refs ippoan/alc-app-s3#352)
--
-- 列を足すだけ。表の GRANT は表単位 (列指定なし)・RLS・purge 関数 (DELETE のみ) は直し不要。
ALTER TABLE alc_api.vein_match_events
    ADD COLUMN bh INTEGER NULL CHECK (bh BETWEEN 0 AND 100000),
    ADD COLUMN bl INTEGER NULL CHECK (bl BETWEEN 0 AND 100000);
COMMENT ON COLUMN alc_api.vein_match_events.bh IS 'モジュールの動作記録の撮影の終わりに出る bH= の値。意味は未確定 (明るすぎ・暗すぎの印と推定)。出なければ NULL';
COMMENT ON COLUMN alc_api.vein_match_events.bl IS 'モジュールの動作記録の撮影の終わりに出る bL= の値。意味は未確定 (明るすぎ・暗すぎの印と推定)。出なければ NULL';
