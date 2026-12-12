-- vein_match_events に照合したときの画面の URL と画面の名前を足す (足すだけ。Refs ippoan/alc-app#953)
--
-- 列を足すだけ。表の GRANT は表単位 (列指定なし)・RLS・purge 関数 (DELETE のみ) は直し不要。
-- CHECK は付けない (値の検査は worker でやる。画面が増えるたびに migration を要らなくするため)。
ALTER TABLE alc_api.vein_match_events
    ADD COLUMN page_url TEXT NULL,
    ADD COLUMN screen TEXT NULL;
COMMENT ON COLUMN alc_api.vein_match_events.page_url IS '照合したときの画面の URL (path + query。300 文字まで。古い端末は送らないので NULL)';
COMMENT ON COLUMN alc_api.vein_match_events.screen IS '照合を呼んだ画面の名前 (kiosk / bp / manager / it-tenko / enroll-try / remote。32 文字まで)。URL に出ない画面内の切り替わり用';
