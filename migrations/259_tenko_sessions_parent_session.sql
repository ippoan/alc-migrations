-- 中断した点呼 (親) に結ぶ点呼 (子) の列 (足すだけ)
-- Refs yhonda-ohishi-alc/alc-app#676
--
-- 中断の再開を、同じ点呼を続けるのではなく、中断した点呼 (親) に結んだ新しい点呼 (子) で行う。
-- 親の記録 (測った値) は上書きしない。子は中断した段から始め、それより前の段の結果を親から写す。
--
-- parent_session_id: 子の点呼が続きとして結ぶ親の点呼。NULL = 親を持たない (今までの点呼はすべて NULL)。
--   外部キーは (tenant_id, parent_session_id) の複合で、同じテナントの点呼だけを指す
--   (172。tenko_sessions の UNIQUE (tenant_id, id) は 172 で在る)。NULL の行は検査しない (MATCH SIMPLE)。
--   子がまた中断したら、その次の子は子を親に指す (鎖になる)。
-- 親 1 件に子は 1 件まで (部分 UNIQUE)。キオスクの「続ける」が 2 回届いても子は 2 件にならない。
--   この索引は親から子を引くのにも使う。
-- RLS のポリシーは表単位 (tenant_id と is_dev) で在るので足さない。tenko_sessions は FORCE ではないので、
-- 外部キーを足すときの既存行の検査は所有者のまま流れる (全行 NULL なので検査は空)。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.tenko_sessions ADD COLUMN parent_session_id UUID NULL;

ALTER TABLE alc_api.tenko_sessions
    ADD CONSTRAINT tenko_sessions_parent_session_id_fkey FOREIGN KEY (tenant_id, parent_session_id)
        REFERENCES alc_api.tenko_sessions (tenant_id, id);

-- 自分自身を親にしない
ALTER TABLE alc_api.tenko_sessions
    ADD CONSTRAINT tenko_sessions_parent_session_not_self CHECK (parent_session_id IS NULL OR parent_session_id <> id);

CREATE UNIQUE INDEX uq_tenko_sessions_parent_session
    ON alc_api.tenko_sessions (tenant_id, parent_session_id)
    WHERE parent_session_id IS NOT NULL;

COMMENT ON COLUMN alc_api.tenko_sessions.parent_session_id IS
    '中断した点呼 (親) の id。この点呼はその続きとして中断した段から始めた子 (NULL = 親なし)';
