-- 本人確認の方法 (identity_method) が空のまま残った通常点呼 4 件を license にする
--
-- 端末の画面が、測定の保存を待つ間に「次の測定へ」で戻ると本人確認の方法を消してから送っていた
-- (ippoan/alc-app#1271 で直した)。2026-12-01 以降で空のまま残った通常点呼のうち、同じ測定に結ばれた打刻が
-- 免許証 (card_kind = license) で、読んだ番号も本人の免許証と一致した 4 件だけを直す。
-- 打刻に種別の無い 1 件は、確かめられないので触らない。
--
-- * id で名指しし、いまも空の行だけを直す。ほかの DB (テスト・staging) では 0 行
-- * 表の所有者で流すので RLS は効かない (tenko_sessions は FORCE でない)

SET LOCAL lock_timeout = '10s';

UPDATE alc_api.tenko_sessions
   SET identity_method = 'license'
 WHERE id IN (
           '2afb0117-6d6e-4d7d-a951-2d6294998a2c',
           '77f7d432-4056-424b-b24d-f3c555f1e792',
           '0861bcfa-9626-4b71-aeed-4e0e6923e876',
           '9c2b9195-0ae1-4a61-97ab-fbf974e12b79'
       )
   AND tenko_method = '通常点呼'
   AND identity_method IS NULL;
