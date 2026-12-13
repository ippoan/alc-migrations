-- 点呼の予定超過のテナントの洗い出しから、テナントの分数の判定を外す (作り直すだけ)
--
-- list_tenko_overdue_tenants() (migration 212) は、予定の時刻 + テナントの分数
-- (tenko_settings.overdue_minutes、行が無ければ 60) を過ぎた予定を持つテナントを返していた。
-- ところが tenko_settings は FORCE ROW LEVEL SECURITY で、所有者のロールで動く定義者関数からも
-- RLS が掛かる。定期のバッチは nil のテナントの transaction でこの関数を呼ぶので行が見えず、
-- 分数は常に 60 になっていた (分数を 60 未満にしたテナントは、その分数では通知されない)。
--
-- 分数の判定は、分数を読める 2 段目 (テナントの transaction の中の印付け、alc-tenko-worker の
-- overdue.rs の sql::CLAIM) だけに任せる。ここでは「未通知で、予定の時刻を過ぎ、未消費か、
-- 消費したセッションの status が completed・cancelled 以外」の予定を持つテナントを返す。
-- 分数に達していないテナントも返るが、2 段目の印付けが 0 件になるだけで、送り過ぎは起きない。
-- tenko_sessions は FORCE ではないので、副問い合わせは 212 のまま読める。
CREATE OR REPLACE FUNCTION alc_api.list_tenko_overdue_tenants()
RETURNS SETOF UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = alc_api AS $$
    SELECT DISTINCT s.tenant_id
      FROM alc_api.tenko_schedules s
     WHERE s.overdue_notified_at IS NULL
       AND s.scheduled_at < NOW()
       AND (s.consumed = FALSE OR COALESCE(
             (SELECT ss.status FROM alc_api.tenko_sessions ss
               WHERE ss.id = s.consumed_by_session_id AND ss.tenant_id = s.tenant_id)
             NOT IN ('completed', 'cancelled'), FALSE));
$$;
REVOKE ALL ON FUNCTION alc_api.list_tenko_overdue_tenants() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION alc_api.list_tenko_overdue_tenants() TO alc_api_app, alc_api_rt;
