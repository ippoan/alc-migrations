-- 名前の付かない着信を LINE WORKS で知らせた時刻を残す (足すだけ)
--
-- * name_notified_at: 番号の持ち主が LINE WORKS に居るのに社員と結び付いていない着信を、知らせた時刻
--   (alc-tenko-worker が送る前に付け、誰にも送れなければ外す)。同じ番号を 2 回知らせないための印。
--   知らせていない行は NULL

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.phone_calls
    ADD COLUMN name_notified_at TIMESTAMPTZ NULL;
