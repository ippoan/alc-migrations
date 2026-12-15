-- 258 の旧列 vitals_auto_remote を消す (contract)
-- Refs yhonda-ohishi-alc/alc-app#676
--
-- 260 で 3 値の vitals_out_of_range_action に置き換え済み。読む側 (measurements) は新列だけを読み、
-- 設定の口 (tenko) も旧列を読み書きしなくなった後に流す。API の vitals_auto_remote (bool) は
-- 古い画面のための互換の欄として tenko が新列から作るので、この列は要らない。
-- DROP COLUMN なので main への merge では自動で入らない (workflow_dispatch の allow_contract=true で流す)。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.tenko_settings DROP COLUMN vitals_auto_remote;

COMMENT ON COLUMN alc_api.tenko_settings.vitals_out_of_range_action IS
    '自動点呼で体温・血圧が許容幅外のときの動き: interrupt = 中断してキオスクで遠隔点呼へ移行/中断を選ぶ / auto_remote = 中断せず自動で遠隔点呼へ / cancel = 選ばせず中断で終える (サーバーの記録は interrupt と同じ)';
