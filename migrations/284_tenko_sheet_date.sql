-- 点呼簿 (Excel) に載せる日付を、着信 (phone_calls) と測定の印 (tenko_measurement_marks) に足す (足すだけ)
--
-- * sheet_date: 運行管理者が「前の日へ」「次の日へ」で移した、点呼簿に載せる日付 (日本時間の日)。
--   NULL は、着信・測定の日 (日本時間) のまま
-- * 例: 0 時を過ぎてから受けた終業の電話を、前の日の点呼簿に載せる
-- * 書くのは alc-tenko-worker (着信の PUT と測定の印の PUT)。読むのは alc-app の点呼簿 (Excel) の画面だけ

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.phone_calls
    ADD COLUMN sheet_date DATE NULL;

ALTER TABLE alc_api.tenko_measurement_marks
    ADD COLUMN sheet_date DATE NULL;
