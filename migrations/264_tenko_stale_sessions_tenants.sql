-- 途中で止まった点呼を持つテナントを横断して引く (足すだけ。Refs yhonda-ohishi-alc/alc-app#676)
--
-- 途中で止まった点呼 (最後の動きから一定時間たった、閉じていないセッション) を、
-- 定期のバッチ (alc-tenko-worker) が 1 時間で「放置のため取消」にする。
-- 取消はテナントの transaction の中で RLS 越しに行う。この関数はその対象のテナントの
-- tenant_id だけを重複なしで返す (セッションの中身は返さない)。形は 212 の list_tenko_overdue_tenants() と同じ。
--
-- 条件:
-- - 閉じた状態 (completed・cancelled・interrupted) は外す。
-- - 判定待ち (judgment_pending。195) は運行管理者の判定を待っている状態なので外す。
-- - 最後の動き = updated_at (NOT NULL。014) が p_minutes 分より前。
-- - 予定超過の通知 (212) を握りつぶさないため、このセッションが消費した予定がまだ
--   未通知 (overdue_notified_at IS NULL) なら外す (通知が済んでから取消の対象になる)。
-- - SECURITY DEFINER なので RLS を通らず、両方の dev 軸の行を数える。
CREATE FUNCTION alc_api.list_tenko_stale_tenants(p_minutes integer)
RETURNS SETOF UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = alc_api AS $$
    SELECT DISTINCT s.tenant_id FROM alc_api.tenko_sessions s
     WHERE s.status NOT IN ('completed', 'cancelled', 'interrupted', 'judgment_pending')
       AND s.updated_at < NOW() - make_interval(mins => p_minutes)
       AND NOT EXISTS (SELECT 1 FROM alc_api.tenko_schedules sc
                        WHERE sc.consumed_by_session_id = s.id AND sc.tenant_id = s.tenant_id
                          AND sc.overdue_notified_at IS NULL);
$$;
REVOKE ALL ON FUNCTION alc_api.list_tenko_stale_tenants(integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION alc_api.list_tenko_stale_tenants(integer) TO alc_api_app, alc_api_rt;
