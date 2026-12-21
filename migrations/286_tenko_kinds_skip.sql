-- 着信 (phone_calls) と測定の印 (tenko_measurement_marks) の点呼の印に「登録しない」(skip) を足す
--
-- 点呼簿 (Excel) の画面の「印なし」の電話・測定に、運行管理者が「×」(点呼簿に登録しない) を付けられるようにする。
-- 始業・中間・終業 (pre / mid / post) と同じ印として残し、もう一度押せば外せる (消さない)。
-- 既存の行は変えない。制約の作り直しだけ (257 と同じ形)。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.phone_calls DROP CONSTRAINT phone_calls_tenko_kinds_check;
ALTER TABLE alc_api.phone_calls ADD CONSTRAINT phone_calls_tenko_kinds_check
    CHECK (tenko_kinds <@ ARRAY['pre', 'mid', 'post', 'skip']);

ALTER TABLE alc_api.tenko_measurement_marks DROP CONSTRAINT tenko_measurement_marks_tenko_kinds_check;
ALTER TABLE alc_api.tenko_measurement_marks ADD CONSTRAINT tenko_measurement_marks_tenko_kinds_check
    CHECK (tenko_kinds <@ ARRAY['pre', 'mid', 'post', 'skip'] AND cardinality(tenko_kinds) > 0);
