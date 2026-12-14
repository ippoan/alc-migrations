-- 企業オプション「自動で遠隔点呼へ」(足すだけ)
-- Refs yhonda-ohishi-alc/alc-app#676
--
-- 自動点呼で体温・血圧が許容幅の外だったときの動きをテナントごとに分ける。
--   false (既定): 点呼を中断し、キオスクが「遠隔点呼へ移行」と「中断」(運行管理者の確認を待つ) の 2 択を出す。
--   true: 2 択を出さず、医療の段からそのまま遠隔点呼へ移る。
-- 既存のテナント (行が在るもの・無いもの) はどちらも false のまま (今の中断の動きを変えない)。
-- RLS のポリシーは表単位で 204 に在るので足さない。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.tenko_settings ADD COLUMN vitals_auto_remote BOOLEAN NOT NULL DEFAULT false;

COMMENT ON COLUMN alc_api.tenko_settings.vitals_auto_remote IS
    '自動点呼で体温・血圧が許容幅外のとき、中断せず自動で遠隔点呼へ移る (false = 中断してキオスクで遠隔点呼へ移行/中断を選ぶ)';
