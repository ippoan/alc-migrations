-- 社員の所属の部門名 (足すだけ)
--
-- 社員の表には所属が無く、乗務員の一覧を営業所で絞れなかった。大石の分は乗務員マスタの同期
-- (nuxt-dtako-admin の relay) が一番星の 社員ﾏｽﾀ.部門C を部門名にして埋める (retire_date = 227 と同じ経路)。
-- 絞り込みと表示にだけ使う名前で、点呼の営業所 (tenko_offices、205) とは別。点呼の判定には使わない。
-- NULL は「部門が分からない・付いていない」。
--
-- 列を足すだけなので RLS と権限は今のまま (employees の行の出し分けは変わらない)。

ALTER TABLE alc_api.employees ADD COLUMN department TEXT;
