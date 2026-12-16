-- 予定ごとの「予定超過を通知する」の印と、業務後の予定の企業設定 2 列を足す (足すだけ)
-- Refs yhonda-ohishi-alc/alc-app#676
--
-- 業務前の予定を作るときに業務後の予定も一緒に作れるようにする。業務後の予定は、乗務員が
-- 予定の時刻どおりに来ないことも多いので、予定ごとに「予定超過を通知する」を外せるようにする。
-- 1. tenko_schedules.overdue_notify: false の予定は予定超過の通知にも期限超過の一覧にも入らない。
-- 2. tenko_settings.post_operation_overdue_notify / post_operation_offset_minutes:
--    業務後の予定を作るときの印の初期値と、時刻の初期値 (業務前の時刻 + 分数)。
-- 3. list_tenko_overdue_tenants() (254) と list_tenko_stale_tenants(integer) (264) を入れ直す。
-- RLS のポリシーと GRANT は表単位で在るので足さない。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.tenko_schedules
    ADD COLUMN overdue_notify BOOLEAN NOT NULL DEFAULT TRUE;

COMMENT ON COLUMN alc_api.tenko_schedules.overdue_notify IS
    '予定超過を通知するか。false の予定は予定超過の通知にも期限超過の一覧にも入らず、止まった点呼の自動取消でも通知を待たない。予定ごとに切り替えられる (消費済みでも)';

ALTER TABLE alc_api.tenko_settings
    ADD COLUMN post_operation_overdue_notify BOOLEAN NULL,
    ADD COLUMN post_operation_offset_minutes INTEGER NULL
        CHECK (post_operation_offset_minutes BETWEEN 1 AND 1440);

COMMENT ON COLUMN alc_api.tenko_settings.post_operation_overdue_notify IS
    '業務前の予定と一緒に業務後の予定を作るときの「予定超過を通知する」(tenko_schedules.overdue_notify) の初期値。NULL は true';
COMMENT ON COLUMN alc_api.tenko_settings.post_operation_offset_minutes IS
    '業務前の予定と一緒に業務後の予定を作るときの時刻の初期値 = 業務前の時刻 + この分数 (1〜1440)。NULL は 480';

-- 3-1. 254 の入れ直し: 印が false の予定は予定超過の対象にしない (AND s.overdue_notify を足しただけ)。
-- 関数名・戻り値・SECURITY DEFINER・search_path・権限は 254 と同じ。
CREATE OR REPLACE FUNCTION alc_api.list_tenko_overdue_tenants()
RETURNS SETOF UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = alc_api AS $$
    SELECT DISTINCT s.tenant_id
      FROM alc_api.tenko_schedules s
     WHERE s.overdue_notified_at IS NULL
       AND s.overdue_notify
       AND s.scheduled_at < NOW()
       AND (s.consumed = FALSE OR COALESCE(
             (SELECT ss.status FROM alc_api.tenko_sessions ss
               WHERE ss.id = s.consumed_by_session_id AND ss.tenant_id = s.tenant_id)
             NOT IN ('completed', 'cancelled'), FALSE));
$$;
REVOKE ALL ON FUNCTION alc_api.list_tenko_overdue_tenants() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION alc_api.list_tenko_overdue_tenants() TO alc_api_app, alc_api_rt;

-- 3-2. 264 の入れ直し: 消費した予定が未通知でも、印が false なら通知は来ないので待たずに取消の対象にする
-- (待つと永久に取消されない)。「未通知の予定なら外す」を「未通知で、かつ通知する予定なら外す」にしただけ。
-- 関数名・戻り値・SECURITY DEFINER・search_path・権限は 264 と同じ。
CREATE OR REPLACE FUNCTION alc_api.list_tenko_stale_tenants(p_minutes integer)
RETURNS SETOF UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = alc_api AS $$
    SELECT DISTINCT s.tenant_id FROM alc_api.tenko_sessions s
     WHERE s.status NOT IN ('completed', 'cancelled', 'interrupted', 'judgment_pending')
       AND s.updated_at < NOW() - make_interval(mins => p_minutes)
       AND NOT EXISTS (SELECT 1 FROM alc_api.tenko_schedules sc
                        WHERE sc.consumed_by_session_id = s.id AND sc.tenant_id = s.tenant_id
                          AND sc.overdue_notified_at IS NULL
                          AND sc.overdue_notify);
$$;
REVOKE ALL ON FUNCTION alc_api.list_tenko_stale_tenants(integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION alc_api.list_tenko_stale_tenants(integer) TO alc_api_app, alc_api_rt;
