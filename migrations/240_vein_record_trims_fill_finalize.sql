-- 指静脈の「本を抜いた記録」に、覚えで埋めた本の数と、管理者が確定した時刻を持たせる (足すだけ。Refs ippoan/alc-app#745)
--
-- 管理者が端末ごとに悪い本を抜いた (224 vein_record_trims) あと、その人がその端末で照合に通ったとき、
-- サーバーが覚えの確かめ (study-check) で本人の承認済みの記録に合格し他の誰とも合わない件を選び、抜いた穴を埋める。
-- 管理者はその端末の記録として「確定」できる。確定した行は reverted_at が NULL のまま (その端末へ配り続ける) で、
-- 「元に戻す」は効かなくなる。承認済みの元の登録 (vein_templates / vein_device_records) と他の端末は変えない。

-- 抜いたあとに覚えの件で埋めた本の数 (穴の数 = cardinality(removed_indexes) - filled_count)。既存の行は 0
ALTER TABLE alc_api.vein_record_trims
    ADD COLUMN filled_count INT NOT NULL DEFAULT 0
        CONSTRAINT vein_record_trims_filled_count_check CHECK (filled_count >= 0);

-- 管理者が確定した時刻。NULL = まだ確定していない (元に戻せる)。既存の行は NULL
ALTER TABLE alc_api.vein_record_trims ADD COLUMN finalized_at TIMESTAMPTZ NULL;
