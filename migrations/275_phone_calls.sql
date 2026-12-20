-- 携帯への電話の着信履歴 (足すだけ)
--
-- 点呼受付の PC に ESP32 (ippoan/hfp-webrtc-bridge) でつないだ携帯への着信を、画面 (alc-app) が自動で残す。
-- ESP32 をつないでいない電話の分は、画面から手で足す。書く・読むのは点呼受付の席とシステム管理者 (alc-tenko-worker)。
--
-- phone_calls
-- * id: 自動の行は画面が着信ごとに決める (鳴り始め・出た・終わったを同じ id で上書きするため)
-- * source: auto = 自動 / manual = 手入力
-- * phone_mac: 着信した携帯の Bluetooth の MAC (小文字・コロン区切り)。自動の行は必ず在る。手入力は分からなければ NULL
-- * caller_number: 相手の番号。非通知・不明は NULL / caller_name・memo: 人が書く欄 (自動の行にも後から書ける)
-- * answered_at: 出た時刻。NULL で ended_at が在れば、出なかった着信
-- * dev: dev端末 (開発用の鍵) が残した行。本番の行と見分けるため
-- * deleted_at: 履歴 1 件を消した印。番号・名前・メモは値ごと消し、行 (どの携帯にいつ) だけを残す — 携帯の履歴を
--   読み直したときに、消した着信が戻らないようにするため
-- phone_call_phones: 携帯の MAC に付けた名前 (「本社の携帯」等)
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.phone_calls (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    source TEXT NOT NULL CHECK (source IN ('auto', 'manual')),
    phone_mac TEXT NULL CHECK (phone_mac ~ '^([0-9a-f]{2}:){5}[0-9a-f]{2}$'),
    caller_number TEXT NULL CHECK (caller_number ~ '^[0-9+*#-]{1,32}$'),
    caller_name TEXT NULL CHECK (char_length(caller_name) BETWEEN 1 AND 100),
    memo TEXT NULL CHECK (char_length(memo) BETWEEN 1 AND 2000),
    started_at TIMESTAMPTZ NOT NULL,
    answered_at TIMESTAMPTZ NULL,
    ended_at TIMESTAMPTZ NULL,
    dev BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ NULL,
    CONSTRAINT phone_calls_auto_phone_check CHECK (source = 'manual' OR phone_mac IS NOT NULL),
    CONSTRAINT phone_calls_deleted_check CHECK (
        deleted_at IS NULL OR (caller_number IS NULL AND caller_name IS NULL AND memo IS NULL)),
    CONSTRAINT phone_calls_time_check CHECK (answered_at >= started_at AND ended_at >= started_at AND ended_at >= answered_at)
);
CREATE INDEX idx_phone_calls_started
    ON alc_api.phone_calls (tenant_id, started_at DESC) WHERE deleted_at IS NULL;
-- 携帯の履歴を読み直したとき、記録済み (消したものも含む) の着信かを引く
CREATE INDEX idx_phone_calls_phone_started
    ON alc_api.phone_calls (tenant_id, phone_mac, started_at);

ALTER TABLE alc_api.phone_calls ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.phone_calls FORCE ROW LEVEL SECURITY;
CREATE POLICY phone_calls_tenant ON alc_api.phone_calls
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.phone_calls TO alc_api_app;

CREATE TABLE alc_api.phone_call_phones (
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    phone_mac TEXT NOT NULL CHECK (phone_mac ~ '^([0-9a-f]{2}:){5}[0-9a-f]{2}$'),
    name TEXT NOT NULL CHECK (char_length(name) BETWEEN 1 AND 100),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (tenant_id, phone_mac)
);

ALTER TABLE alc_api.phone_call_phones ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.phone_call_phones FORCE ROW LEVEL SECURITY;
CREATE POLICY phone_call_phones_tenant ON alc_api.phone_call_phones
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.phone_call_phones TO alc_api_app;
