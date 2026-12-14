-- 過去の測定のうち、アルコールの値が 0 より上なのに判定が normal (遠隔は pass) の行を over (遠隔は fail) に直す
-- Refs ippoan/alc-app#983
--
-- 測定器 (FC-1200) は 0.19 mg/L のように値が出ていても本体の判定を「正常」で返すことがあり、
-- これまで測定 (measurements) の result に normal (遠隔は pass) のまま保存されていた。
-- 決定 (2026-12-14): 値が 0 より上の測定を normal / pass で記録しない。今後の分は送る側 (端末) とサーバーで
-- over / fail にして保存し、以前のデータは測定の行を書き換えてそろえる (この migration)。
--
-- * 対象は result が normal / pass で alcohol_level > 0 の行だけ。normal → over、pass → fail。
--   値が 0・NULL・NaN の行、他の判定 (over / fail / error) の行は変えない。PostgreSQL では NaN が
--   どの数より大きい (NaN > 0 が真) ので、NaN は条件で明示して外す
-- * dev の軸 (is_dev) の行も対象
-- * 点呼の記録 (tenko_records) には触らない。記録は書き換えできない (UPDATE を trigger が拒む) ので範囲外。
--   この後、記録の record_data は normal のまま、測定は over になり食い違うが、それは意図どおり
--   (記録はその時点で確定したものを残し、測定の判定をそろえる)
-- * 機器の生の受信 (hub_measurements) にも触らない
-- * updated_at は変えない (199 と同じ。180 の確定待ちの一覧が updated_at で拾うので、書き換えた行を
--   新しく完了したものとして再び拾わせないため)
-- * 表の所有者で流すので RLS は効かない (measurements は FORCE でない)
-- * 書き換えた件数を判定ごとに NOTICE で出す

SET LOCAL lock_timeout = '10s';

DO $$
DECLARE
    n_normal bigint;
    n_pass bigint;
BEGIN
    WITH upd AS (
        UPDATE alc_api.measurements
           SET result = CASE result WHEN 'normal' THEN 'over' WHEN 'pass' THEN 'fail' END
         WHERE result IN ('normal', 'pass')
           AND alcohol_level > 0
           AND alcohol_level <> 'NaN'
        RETURNING result
    )
    SELECT count(*) FILTER (WHERE result = 'over'),
           count(*) FILTER (WHERE result = 'fail')
      INTO n_normal, n_pass
      FROM upd;
    RAISE NOTICE '256: normal → over に直した測定: %', n_normal;
    RAISE NOTICE '256: pass → fail に直した測定: %', n_pass;
END $$;
