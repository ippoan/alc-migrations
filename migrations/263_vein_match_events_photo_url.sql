-- 指静脈の照合の記録に、照合のときに撮った顔写真の URL の列を足す (足すだけ)
-- Refs yhonda-ohishi-alc/alc-app#676
--
-- 認証の履歴 (指静脈と顔) の指静脈の行にも写真を出すための列。全部の画面・全部の回 (本人も不一致も) で撮る。
-- 置き場は顔の face_auth_events.photo_url (253) と同じ。値の検査は worker でやる (CHECK は付けない)。
-- RLS のポリシーと GRANT は表単位で在るので足さない。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.vein_match_events
    ADD COLUMN photo_url TEXT;

COMMENT ON COLUMN alc_api.vein_match_events.photo_url IS
    '照合のときに撮った顔写真の URL。顔の face_auth_events.photo_url (253) と同じ置き場。古い行と撮れなかった回は NULL';
