-- 点呼の定期のバッチがテナントを横断して引く口を 2 つ (足すだけ。Refs yhonda-ohishi-alc/alc-app#676)
--
-- 1. list_tenko_stale_tenants(p_minutes) を足す: 途中で止まった点呼を 1 時間で自動取消するため。
-- 2. list_it_tenko_pending_tenants() (217) を入れ直す: 毎朝の判定待ちのまとめに、IT点呼 に加えて
--    遠隔点呼 の判定待ちも入れるため。
--
-- 1.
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

-- 2. 毎朝の判定待ちのまとめのテナント (217 の入れ直し)。
-- 遠隔点呼 も、乗務員の側が終わると判定待ち (judgment_pending。195) になり運行管理者の判定を待つので、
-- 毎朝のまとめに入れる。遠隔点呼 は途中の段でも manager_judgment が NULL なので status で絞る。
-- IT点呼 は今までどおり status を問わない (管理画面の一覧と同じ)。dev端末の行 (is_dev) は数えない。
-- 関数名・戻り値・SECURITY DEFINER・search_path・権限は 217 と同じ。
CREATE OR REPLACE FUNCTION alc_api.list_it_tenko_pending_tenants()
RETURNS SETOF UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = alc_api AS $$
    SELECT DISTINCT s.tenant_id
      FROM alc_api.tenko_sessions s
     WHERE (s.tenko_method = 'IT点呼'
            OR (s.tenko_method = '遠隔点呼' AND s.status = 'judgment_pending'))
       AND s.manager_judgment IS NULL
       AND s.is_dev = FALSE;
$$;
REVOKE ALL ON FUNCTION alc_api.list_it_tenko_pending_tenants() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION alc_api.list_it_tenko_pending_tenants() TO alc_api_app, alc_api_rt;
