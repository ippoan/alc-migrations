-- 点呼の再開 1 回ごとの記録 (足すだけ。認定要件 12「業務前自動点呼が再開された旨を、自動的に記録・保存」)
--
-- 運行管理者による再開 (`POST /tenko/sessions/{id}/resume`) と、キオスクでの本人確認つきの再開
-- (`POST /tenko/sessions/{id}/self-resume`) は、点呼 (tenko_sessions) の列 (resumed_at・resume_reason・
-- resumed_by_user_id・resumed_by_name・resume_identity_method) を上書きするだけだった。書き換えできない
-- 記録 (tenko_records) には再開の後に完了・中止まで進んだ点呼の行にしか載らず、再開したまま完了しなかった
-- 点呼と、2 回以上再開した点呼の前の再開は残らなかった。
--
-- tenko_resume_events: 再開 1 回 = 1 行。点呼 1 件に何行でも足せる。
-- 書き換え・削除は tenko_record_judgments (220) と同じく trigger で拒む (追記だけ)。
--   kind は manager (運行管理者の再開) / self (キオスクの本人確認つき再開)。
--   manager のときは理由と再開した人の氏名が必須 (空白だけも不可。今の再開の口が必須にしているのと同じ)。
--   resumed_by_user_id は再開した利用者 (users の id)。tenko_sessions.resumed_by_user_id (014) と同じく外部キーは付けない。
--   resumed_by_name はその時点の氏名の写し (後で変わっても残す)。
--   identity_method は self のときの本人確認の方法 (209 の resume_identity_method と同じ値)。
--   resume_to は再開後の段 (tenko_sessions.status の値)。
-- tenko_identity_events (221) との分担: 221 は本人確認の記録で、キオスクの再開の本人確認は今どおりそちら。
-- この表は再開という出来事そのもの (誰が・いつ・理由・再開後の段)。kind = 'self' の identity_method は 221 と同じ値の写し。
--
-- tenko_sessions と同じく is_dev の軸を持つ (153)。既定値は接続の app.device_dev から決まる。
-- 外部キーは (tenant_id, <列>) の複合にする (172。tenko_sessions の UNIQUE (tenant_id, id) は 172 で在る)。
-- 追記だけの表: alc_api_app に UPDATE / DELETE を渡さない (230 と同じ)。alc_api_rt (158 の既定の権限で付く) も
-- 含めて書き換え・削除は trigger で拒む。
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない (忘れると本番で 502)。
-- alc_api_rt へは 158 の ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.tenko_resume_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id),
    session_id UUID NOT NULL,
    kind TEXT NOT NULL CHECK (kind IN ('manager', 'self')),
    reason TEXT NULL,
    resumed_by_user_id UUID NULL,
    resumed_by_name TEXT NULL,
    identity_method TEXT NULL CHECK (identity_method IS NULL OR identity_method IN ('vein', 'face')),
    resume_to TEXT NOT NULL,
    is_dev BOOLEAN NOT NULL DEFAULT (coalesce(current_setting('app.device_dev', true), '') = '1'),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT tenko_resume_events_session_id_fkey FOREIGN KEY (tenant_id, session_id)
        REFERENCES alc_api.tenko_sessions (tenant_id, id),
    -- 運行管理者の再開は理由と氏名がそろう
    CONSTRAINT tenko_resume_events_manager_check CHECK (
        kind <> 'manager'
        OR (reason IS NOT NULL AND btrim(reason) <> ''
            AND resumed_by_name IS NOT NULL AND btrim(resumed_by_name) <> '')
    )
);
CREATE INDEX idx_tenko_resume_events_session
    ON alc_api.tenko_resume_events (tenant_id, session_id, created_at);

ALTER TABLE alc_api.tenko_resume_events ENABLE ROW LEVEL SECURITY;
CREATE POLICY tenant_isolation_tenko_resume_events ON alc_api.tenko_resume_events
    USING (
        tenant_id = current_setting('app.current_tenant_id')::UUID
        AND is_dev = (coalesce(current_setting('app.device_dev', true), '') = '1')
    )
    WITH CHECK (
        tenant_id = current_setting('app.current_tenant_id')::UUID
        AND is_dev = (coalesce(current_setting('app.device_dev', true), '') = '1')
    );
GRANT SELECT, INSERT ON alc_api.tenko_resume_events TO alc_api_app;

-- 改ざん防止: 追記だけ (UPDATE / DELETE を拒む)
CREATE FUNCTION alc_api.prevent_tenko_resume_event_modification()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = alc_api
AS $$
BEGIN
    RAISE EXCEPTION 'tenko_resume_events cannot be modified or deleted (tamper prevention)';
END;
$$;

CREATE TRIGGER trg_prevent_tenko_resume_event_update
    BEFORE UPDATE ON alc_api.tenko_resume_events
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_tenko_resume_event_modification();

CREATE TRIGGER trg_prevent_tenko_resume_event_delete
    BEFORE DELETE ON alc_api.tenko_resume_events
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_tenko_resume_event_modification();
