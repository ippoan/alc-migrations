-- 中断した点呼を「中断で終了」した記録の列を足す (足すだけ)
-- Refs yhonda-ohishi-alc/alc-app#676
--
-- 運行管理者の確認待ちの中断を、再開もキャンセルもせず「中断」のまま確定させて枠から外す口のための列。
-- status は interrupted のまま変えず、終えた時刻・終えた人・理由だけを残す。
-- interrupt_closed_at が NULL でない点呼は終了済みで、再開できない。
-- RLS のポリシーと GRANT は表単位で在るので足さない。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.tenko_sessions
    ADD COLUMN interrupt_closed_at TIMESTAMPTZ,
    ADD COLUMN interrupt_closed_by_user_id UUID,
    ADD COLUMN interrupt_closed_by_name TEXT,
    ADD COLUMN interrupt_close_reason TEXT;

COMMENT ON COLUMN alc_api.tenko_sessions.interrupt_closed_at IS
    '中断した点呼を運行管理者が「中断で終了」した時刻。NULL = 終了していない。status は interrupted のまま';
COMMENT ON COLUMN alc_api.tenko_sessions.interrupt_closed_by_user_id IS
    '中断で終了した管理者のユーザー ID (管理者ログインのとき)。運行管理者の席の鍵で終えたときは NULL';
COMMENT ON COLUMN alc_api.tenko_sessions.interrupt_closed_by_name IS
    '中断で終了した運行管理者の氏名';
COMMENT ON COLUMN alc_api.tenko_sessions.interrupt_close_reason IS
    '中断で終了した理由 (任意)。空なら NULL';
