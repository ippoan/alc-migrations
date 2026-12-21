-- 不具合の報告を届ける LINE WORKS のグループ「alc報告 <報告者名>」を、報告者ごとに 1 つ覚える (足すだけ)
--
-- bot が報告者ごとにグループを作り、その channel_id をここに残す。2 回目からは同じグループに投稿する。
-- 102 の lineworks_channels は使わない (一意が (bot_config_id, channel_id) で報告者の列が無く、
-- webhook の join / leave で書き換わるため)。
-- 書く・読むのは alc-notify-worker (tenant_tx の中で SELECT / UPSERT)。
--
-- * reporter_lineworks_user_id: 報告者の LINE WORKS の userId。テナントの中で 1 人 1 行
-- * bot_config_id: グループを作った bot。外部キーは (tenant_id, 列) の複合 (172)
-- * channel_id: LINE WORKS のグループの channel_id
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.bug_report_lineworks_channels (
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    reporter_lineworks_user_id TEXT NOT NULL,
    bot_config_id UUID NOT NULL,
    channel_id TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (tenant_id, reporter_lineworks_user_id),
    CONSTRAINT bug_report_lineworks_channels_bot_config_id_fkey FOREIGN KEY (tenant_id, bot_config_id)
        REFERENCES alc_api.bot_configs (tenant_id, id) ON DELETE CASCADE
);

ALTER TABLE alc_api.bug_report_lineworks_channels ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.bug_report_lineworks_channels FORCE ROW LEVEL SECURITY;
CREATE POLICY bug_report_lineworks_channels_tenant ON alc_api.bug_report_lineworks_channels
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.bug_report_lineworks_channels TO alc_api_app;
