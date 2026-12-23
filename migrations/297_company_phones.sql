-- 会社の携帯の台帳 company_phones と、対処の記録 company_phone_events (足すだけ)
--
-- キオスクに会社の携帯を USB でつないで設定・更新するとき (alc-app の「スマホの画面を共有」)、つないだ携帯の
-- 今の状態を台帳に、したことを記録に残す。書くのは alc-devices-worker。
--
-- company_phones: 1 行 = 携帯 1 台。つなぐたびに今の状態へ上書きする
--   * device_key は携帯の製造番号の SHA-256 (hex)。製造番号そのものは置かない。同じ携帯かの見分けにだけ使う
--   * phone_number は数字だけ。携帯から読めない・まだ入れていないときは NULL
--   * 使っている社員は持たない (管理ツールの側で見る)
-- company_phone_events: したことの追記。直す・消す口は作らない
--   * kind: connected = つないだ / os_updated = 本体の版が変わった / manager_updated = 管理ツールの版が変わった /
--     redirect_set = 通話転送アプリを管理ツールにした / wifi_connected = Wi-Fi につながった / synced = 管理ツールを同期した /
--     debugging_off = USB デバッグを切って終えた / memo = 人が書いた対処のメモ
--   * before_value・after_value: 版の変化の前と後。detail: メモの本文、同期した日時
--   * device_id: 操作したキオスクの端末 ID (247・282 と同じ形)。ログインで書いたときは NULL
--   * Wi-Fi の名前・パスワードは残さない
--
-- 記録から台帳への外部キーは (tenant_id, phone_id) の複合 (172)。
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.company_phones (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    device_key TEXT NOT NULL CHECK (device_key ~ '^[0-9a-f]{64}$'),
    phone_number TEXT CHECK (phone_number ~ '^[0-9]{10,15}$'),
    model TEXT NOT NULL CHECK (char_length(model) BETWEEN 1 AND 64),
    os_version TEXT NOT NULL CHECK (char_length(os_version) <= 32),
    build TEXT NOT NULL CHECK (char_length(build) <= 128),
    manager_version TEXT NOT NULL CHECK (char_length(manager_version) <= 64),
    redirect_set BOOLEAN NOT NULL,
    wifi_connected BOOLEAN NOT NULL,
    first_connected_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_connected_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT company_phones_tenant_id_id_key UNIQUE (tenant_id, id),
    CONSTRAINT company_phones_device_key_key UNIQUE (tenant_id, device_key)
);

ALTER TABLE alc_api.company_phones ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.company_phones FORCE ROW LEVEL SECURITY;
CREATE POLICY company_phones_tenant ON alc_api.company_phones
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.company_phones TO alc_api_app;

CREATE TABLE alc_api.company_phone_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    phone_id UUID NOT NULL,
    kind TEXT NOT NULL CONSTRAINT company_phone_events_kind_check CHECK (kind IN (
        'connected', 'os_updated', 'manager_updated', 'redirect_set', 'wifi_connected', 'synced', 'debugging_off', 'memo')),
    before_value TEXT CHECK (char_length(before_value) <= 160),
    after_value TEXT CHECK (char_length(after_value) <= 160),
    detail TEXT CHECK (char_length(detail) BETWEEN 1 AND 500),
    device_id TEXT CHECK (device_id ~ '^[A-Za-z0-9:_-]{1,64}$'),
    created_at TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp(),
    CONSTRAINT company_phone_events_phone_id_fkey FOREIGN KEY (tenant_id, phone_id)
        REFERENCES alc_api.company_phones (tenant_id, id) ON DELETE CASCADE
);
CREATE INDEX idx_company_phone_events_phone
    ON alc_api.company_phone_events (tenant_id, phone_id, created_at DESC);

ALTER TABLE alc_api.company_phone_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.company_phone_events FORCE ROW LEVEL SECURITY;
CREATE POLICY company_phone_events_tenant ON alc_api.company_phone_events
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.company_phone_events TO alc_api_app;
