-- 企業設定「体温・血圧が許容幅外のときの動き」を 3 択にする (足すだけ)
-- Refs yhonda-ohishi-alc/alc-app#676
--
-- 258 の vitals_auto_remote (bool) を 3 値の列に置き換える。
--   'interrupt' (既定): 点呼を中断し、キオスクが「遠隔点呼へ移行」と「中断」の 2 択を出す (258 の false)。
--   'auto_remote': 2 択を出さず、医療の段からそのまま遠隔点呼へ移る (258 の true)。
--   'cancel': 2 択を出さず中断で終える。サーバーでは 'interrupt' と同じ中断の記録で、違いは画面だけ。
-- 既存の行は vitals_auto_remote が true なら 'auto_remote'、それ以外は 'interrupt' (今の動きを変えない)。
-- 旧列 vitals_auto_remote は、いま本番で動く worker が読むので残す (消すのは後の別 PR)。
-- RLS のポリシーと GRANT は表単位で在るので足さない。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.tenko_settings
    ADD COLUMN vitals_out_of_range_action TEXT NOT NULL DEFAULT 'interrupt'
    CHECK (vitals_out_of_range_action IN ('interrupt', 'auto_remote', 'cancel'));

UPDATE alc_api.tenko_settings SET vitals_out_of_range_action = 'auto_remote' WHERE vitals_auto_remote;

COMMENT ON COLUMN alc_api.tenko_settings.vitals_out_of_range_action IS
    '自動点呼で体温・血圧が許容幅外のときの動き: interrupt = 中断してキオスクで遠隔点呼へ移行/中断を選ぶ / auto_remote = 中断せず自動で遠隔点呼へ / cancel = 選ばせず中断で終える (サーバーの記録は interrupt と同じ)。旧列 vitals_auto_remote は互換のため残す';
