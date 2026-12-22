-- 点呼の印 (tenko_kinds) が、画面が自動で付けた物かを、着信 (phone_calls) と測定の印 (tenko_measurement_marks) に足す (足すだけ)
--
-- * tenko_auto: true = alc-app の点呼簿がデジタコの動態から自動で付けた印 / false = 人が付けた印 (今までの行は全部こちら)
-- * 自動の印は付け直せるが、人の印は自動では変えない (alc-tenko-worker が書くときに確かめる)

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.phone_calls
    ADD COLUMN tenko_auto BOOLEAN NOT NULL DEFAULT false;

ALTER TABLE alc_api.tenko_measurement_marks
    ADD COLUMN tenko_auto BOOLEAN NOT NULL DEFAULT false;
