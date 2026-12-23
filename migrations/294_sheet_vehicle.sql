-- 点呼簿 (Excel) で手で選んだ車番を、着信 (phone_calls) と測定の印 (tenko_measurement_marks) に足す
--
-- * sheet_vehicle: 同じ日に 2 台以上の車に乗った人の電話・測定を、運行管理者が別の車の行へ移したときの車番 (数字だけ。例: 3882)。
--   NULL は、運行・デジタコの位置から決まる車のまま
-- * 測定の印は、印を全部外したら行ごと消していた (280)。印が無くても、選んだ車番が在れば行を残せるように制約を緩める
-- * 書くのは alc-tenko-worker。読むのは alc-app の点呼簿 (Excel) の画面だけ

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.phone_calls
    ADD COLUMN sheet_vehicle TEXT NULL
        CONSTRAINT phone_calls_sheet_vehicle_check CHECK (sheet_vehicle ~ '^[0-9]{1,10}$');

ALTER TABLE alc_api.tenko_measurement_marks
    ADD COLUMN sheet_vehicle TEXT NULL
        CONSTRAINT tenko_measurement_marks_sheet_vehicle_check CHECK (sheet_vehicle ~ '^[0-9]{1,10}$');

ALTER TABLE alc_api.tenko_measurement_marks DROP CONSTRAINT tenko_measurement_marks_tenko_kinds_check;
ALTER TABLE alc_api.tenko_measurement_marks ADD CONSTRAINT tenko_measurement_marks_tenko_kinds_check
    CHECK (tenko_kinds <@ ARRAY['pre', 'mid', 'post', 'skip'] AND (cardinality(tenko_kinds) > 0 OR sheet_vehicle IS NOT NULL));
