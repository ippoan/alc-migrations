-- 企業設定 ③ 中止のときに記録する「理由」と「代替措置」の文の列を足す (足すだけ)
-- Refs yhonda-ohishi-alc/alc-app#676
--
-- vitals_out_of_range_action が 'cancel' (③ 中止) の会社では、体温・血圧が許容幅外のとき
-- 中断と同時に「中断で終了」になる。そのとき従事できないと判断した理由と代替措置を記録するため、
-- 会社ごとの文を企業設定に持たせる。NULL (または空) ならサーバーの既定文を使う。
-- あわせて 262 の tenko_sessions の列の説明を、③ 中止の自動の終了でも氏名・理由が入る形に張り直す。
-- RLS のポリシーと GRANT は表単位で在るので足さない。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.tenko_settings
    ADD COLUMN vitals_cancel_reason TEXT NULL,
    ADD COLUMN vitals_cancel_alternative_measure TEXT NULL;

COMMENT ON COLUMN alc_api.tenko_settings.vitals_cancel_reason IS
    '企業設定「許容幅外のときの動き」が cancel (③ 中止) で自動で中断を終えたときに記録する理由の文。NULL または空ならサーバーの既定文';
COMMENT ON COLUMN alc_api.tenko_settings.vitals_cancel_alternative_measure IS
    '企業設定「許容幅外のときの動き」が cancel (③ 中止) で自動で中断を終えたときに記録する代替措置の文。NULL または空ならサーバーの既定文';

COMMENT ON COLUMN alc_api.tenko_sessions.interrupt_closed_by_name IS
    '中断で終了にした運行管理者の氏名。企業設定 ③ 中止で自動で終えたときは点呼の責任者 (responsible_manager_name)';
COMMENT ON COLUMN alc_api.tenko_sessions.interrupt_close_reason IS
    '中断で終了した理由。企業設定 ③ 中止で自動で終えたときは企業設定の理由の文 (vitals_cancel_reason)、空ならサーバーの既定文';
