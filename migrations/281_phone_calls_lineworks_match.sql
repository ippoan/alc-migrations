-- 着信の番号が LINE WORKS のメンバーに在ったかを残す (足すだけ)
--
-- * lineworks_match: 最後に引いた結果 (alc-tenko-worker が、番号から社員を引くときに書く)
--   none = 居ない / one = 1 人 / many = 2 人以上が同じ番号。NULL は、まだ引いていない
-- * 誰の番号か (LINE WORKS の userId) は残さない
-- * 着信を消す・番号を書き直すと NULL に戻す (alc-tenko-worker の SQL)

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.phone_calls
    ADD COLUMN lineworks_match TEXT NULL
        CONSTRAINT phone_calls_lineworks_match_check CHECK (lineworks_match IN ('none', 'one', 'many'));
