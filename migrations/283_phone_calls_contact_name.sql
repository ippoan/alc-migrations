-- 着信に、携帯が連絡先から付けてくる名前を残す (足すだけ)
--
-- * phone_contact_name: 携帯の通話履歴 (ESP32 の HISTORY) に、携帯が連絡先から付けてくる名前
--   (alc-tenko-worker が履歴を受けたときに書く)。NULL は、名前が来ていない
-- * 着信の行には出さず、点呼受付の「電話帳に登録」の名前の初期値にだけ使う
-- * 手入力の caller_name とは別
-- * 着信を消す・番号を書き直すと NULL に戻す (alc-tenko-worker の SQL)

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.phone_calls
    ADD COLUMN phone_contact_name TEXT NULL
        CONSTRAINT phone_calls_phone_contact_name_check CHECK (char_length(phone_contact_name) <= 100);
