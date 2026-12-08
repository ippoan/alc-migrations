-- 測定の「中断」を記録する (足すだけ)
--
-- キオスクの通常点呼は、免許証をかざすと測定の行を status = 'started' で作る。途中でキャンセル
-- したり画面を離れたりすると何も記録されず started のまま残り、打刻履歴に「確定待ち」と出ていた。
-- 画面が途中でやめた測定に status = 'interrupted' と理由を送るので、それを受けられるようにする。
--
-- * status の CHECK に 'interrupted' を足す (011 の制約の作り直し。既存の行は変えない)
-- * interrupt_reason: 'cancel' = キャンセルした / 'left' = 画面を離れた。NULL は中断していない
--   (今までの記録を含む)
--
-- 列を足すだけなので RLS と権限は今のまま (measurements の行の出し分けは変わらない)。
-- Refs ippoan/alc-app#857

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.measurements DROP CONSTRAINT measurements_status_check;
ALTER TABLE alc_api.measurements ADD CONSTRAINT measurements_status_check
    CHECK (status IN ('started', 'completed', 'interrupted'));

ALTER TABLE alc_api.measurements ADD COLUMN interrupt_reason TEXT
    CHECK (interrupt_reason IN ('cancel', 'left'));
