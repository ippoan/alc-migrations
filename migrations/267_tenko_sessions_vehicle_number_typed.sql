-- 点呼のセッションに、乗務員が車両番号の段で打った値の列を足す (足すだけ)
-- Refs yhonda-ohishi-alc/alc-app#676
--
-- キオスクの車両番号の段で「この番号で登録して次へ」を押したとき、候補がちょうど 1 件なら
-- その候補で登録する。そのとき乗務員が入力欄に打った値 (例: 車番の下 4 桁) が残らなくなるので、
-- 登録した車両番号 (vehicle_number) とは別に、打った値をそのまま残す。候補を押して登録したときも、
-- 打っていれば残す。打っていなければ NULL。
-- RLS のポリシーと GRANT は表単位で在るので足さない。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.tenko_sessions
    ADD COLUMN vehicle_number_typed TEXT NULL;

COMMENT ON COLUMN alc_api.tenko_sessions.vehicle_number_typed IS
    'キオスクの車両番号の段で乗務員が入力欄に打った値 (前後の空白を除く)。候補から登録したときも残す。打っていなければ NULL';
