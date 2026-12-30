-- IT点呼の呼び出しを、席の警報と同じ記録 seat_alarm_deliveries に載せる (列を足すだけ)
-- Refs ippoan/alc-app#1340
--
--   * kind: 'seat_alarm' = 席の警報 / 'call' = IT点呼の呼び出し。書かない版の alc-devices-worker の行は 'seat_alarm' になる
--   * result: 呼び出しの結果 (警報の行では NULL のまま)。携帯が知らせた最初の 1 つだけを書く
--       answered = この携帯で出た / answered_elsewhere = ほかの端末が出た / rejected = 拒否 / missed = 不在 /
--       gone = 相手が切った。NULL = 知らせが来ていない
--
-- 呼び出しの行は action = 'start'、seat_id = 部屋の ID (試しは 'test')、at = sent_at、stopped_at = 終わった時刻。
-- 表は 303 のままなので、RLS・権限は変わらない。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.seat_alarm_deliveries
    ADD COLUMN kind TEXT NOT NULL DEFAULT 'seat_alarm' CHECK (kind IN ('seat_alarm', 'call')),
    ADD COLUMN result TEXT NULL
        CHECK (result IN ('answered', 'answered_elsewhere', 'rejected', 'missed', 'gone'));

COMMENT ON TABLE alc_api.seat_alarm_deliveries IS
    '席の警報と IT点呼の呼び出しを携帯へ送った記録 (1 台に 1 回送るごとに 1 行。送った時刻と届いた時刻)';
