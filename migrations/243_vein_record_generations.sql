-- 指静脈の記録を「世代」で持つための表 (足すだけ。Refs ippoan/alc-app#745)
--
-- 登録するたびにその人の新しい世代ができる。世代ごとに、登録した端末・承認の状態・印・備考を持つ。
-- 全端末に配るのは「承認済みの一番新しい世代」1 つ。この migration は表を足すだけで、既存の表は変えない。
-- 中身 (移行・読み書き) は別の PR。ここでは空の表ができるだけなので、本番へ流れても何も変わらない。
--
--   vein_record_generations  世代 (記録・承認・登録した端末)
--   vein_generation_trims    世代の印 (外した枚。元の記録は書き換えず別に持つ)
--   vein_generation_notes    世代の備考 (追記だけ。間違いは取り下げ)
--
-- RLS・権限は vein_record_trims (224) と同じ形。is_dev は vein_templates (179) と同じ方式
-- (app.device_dev が既定値、RLS に AND)。

-- 1. 世代
CREATE TABLE alc_api.vein_record_generations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    employee_id UUID NOT NULL,
    is_dev BOOLEAN NOT NULL DEFAULT (coalesce(current_setting('app.device_dev', true), '') = '1'),
    -- 人ごとの通し番号 (1 から)
    generation INT NOT NULL
        CONSTRAINT vein_record_generations_generation_check CHECK (generation >= 1),
    -- 登録した元の記録 (base64)。書き換えない。印は vein_generation_trims
    record TEXT NOT NULL,
    -- 配る記録の hash と同じ式 (先頭 6 バイトの 16 進 12 文字)。端末の報告との突き合わせに使う
    record_hash TEXT NOT NULL
        CONSTRAINT vein_record_generations_record_hash_check CHECK (char_length(record_hash) BETWEEN 1 AND 64),
    -- 元の枚数
    entry_count INT NOT NULL
        CONSTRAINT vein_record_generations_entry_count_check CHECK (entry_count >= 0),
    -- 登録した端末 (X-Device-Id と同じ値)。移行した旧い基で分からないものは NULL
    registered_device_id TEXT NULL
        CONSTRAINT vein_record_generations_device_id_check CHECK (char_length(registered_device_id) BETWEEN 1 AND 64),
    -- pending = 承認待ち / approved = 承認済み / revoked = 取り消し
    status TEXT NOT NULL DEFAULT 'pending'
        CONSTRAINT vein_record_generations_status_check CHECK (status IN ('pending', 'approved', 'revoked')),
    -- register = 登録 / add_finger = この端末の指を足す / grow = 覚えから育てた / migrated = 移行
    origin TEXT NOT NULL
        CONSTRAINT vein_record_generations_origin_check
        CHECK (origin IN ('register', 'add_finger', 'grow', 'migrated')),
    -- auto = 自動判定 / strict_line = 厳しい線を通った枚だけで組んだ / admin = 管理者 / manager = 運行管理者の指 / migrated = 移行
    approval_kind TEXT NULL
        CONSTRAINT vein_record_generations_approval_kind_check
        CHECK (approval_kind IN ('auto', 'strict_line', 'admin', 'manager', 'migrated')),
    approved_at TIMESTAMPTZ NULL,
    -- 承認した管理者のログインの user_id / 承認した運行管理者の社員 ID
    approved_by_user_id UUID NULL,
    approved_by_employee_id UUID NULL,
    revoked_at TIMESTAMPTZ NULL,
    revoked_by_user_id UUID NULL,
    -- manual = 手で取り消し / rollback = 1 つ前に戻した / replaced = 同じ端末の次の登録で置き換わった
    revoke_reason TEXT NULL
        CONSTRAINT vein_record_generations_revoke_reason_check
        CHECK (revoke_reason IN ('manual', 'rollback', 'replaced')),
    -- 端末が「版」として比べる値。登録で created_at と同じ。承認では変えない。印を付ける・戻すときだけ進める
    content_version TIMESTAMPTZ NOT NULL DEFAULT now(),
    -- 移行専用: 元の行 (base = 基 / device = 端末の記録) と、その行の ID・updated_at。移行を再実行しても重ならないようにする
    source_kind TEXT NULL
        CONSTRAINT vein_record_generations_source_kind_check CHECK (source_kind IN ('base', 'device')),
    source_id TEXT NULL,
    source_updated_at TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT vein_record_generations_employee_id_fkey FOREIGN KEY (tenant_id, employee_id)
        REFERENCES alc_api.employees (tenant_id, id) ON DELETE CASCADE,
    -- 世代の印・備考が (tenant_id, id) の複合で指せるように
    CONSTRAINT vein_record_generations_tenant_id_id_key UNIQUE (tenant_id, id),
    CONSTRAINT vein_record_generations_generation_key UNIQUE (tenant_id, employee_id, is_dev, generation),
    -- 承認済みなら承認の時刻と方法、取り消しなら取り消しの時刻 (取り消しの前に承認されたものは両方残る)
    CONSTRAINT vein_record_generations_approved_check
        CHECK (status <> 'approved' OR (approved_at IS NOT NULL AND approval_kind IS NOT NULL)),
    CONSTRAINT vein_record_generations_revoked_check
        CHECK (status <> 'revoked' OR revoked_at IS NOT NULL),
    -- 移行の元の行は 3 つ揃えて持つ
    CONSTRAINT vein_record_generations_source_check
        CHECK ((source_kind IS NULL AND source_id IS NULL AND source_updated_at IS NULL)
            OR (source_kind IS NOT NULL AND source_id IS NOT NULL AND source_updated_at IS NOT NULL))
);

-- 移行を何度流しても同じ元の行から 2 つ作らない
CREATE UNIQUE INDEX vein_record_generations_source_key
    ON alc_api.vein_record_generations (tenant_id, source_kind, source_id, source_updated_at)
    WHERE source_kind IS NOT NULL;
-- 配る世代 (承認済みで一番番号が大きい) を引く
CREATE INDEX vein_record_generations_approved_idx
    ON alc_api.vein_record_generations (tenant_id, employee_id, generation DESC)
    WHERE status = 'approved';
-- 承認待ちの一覧
CREATE INDEX vein_record_generations_pending_idx
    ON alc_api.vein_record_generations (tenant_id, employee_id, generation DESC)
    WHERE status = 'pending';

ALTER TABLE alc_api.vein_record_generations ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.vein_record_generations FORCE ROW LEVEL SECURITY;
CREATE POLICY vein_record_generations_tenant ON alc_api.vein_record_generations
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID
        AND is_dev = (coalesce(current_setting('app.device_dev', true), '') = '1'))
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID
        AND is_dev = (coalesce(current_setting('app.device_dev', true), '') = '1'));
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない (忘れると本番で 502)
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.vein_record_generations TO alc_api_app;

-- 2. 世代の印 (外した枚。位置は世代の元の記録の中での順)
CREATE TABLE alc_api.vein_generation_trims (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    generation_id UUID NOT NULL,
    employee_id UUID NOT NULL,
    -- 外した枚の位置 (0 始まり)
    removed_indexes INT[] NOT NULL,
    -- 残りの枚で組み直した記録 (base64) とその hash
    trimmed_record TEXT NOT NULL,
    trimmed_hash TEXT NOT NULL
        CONSTRAINT vein_generation_trims_trimmed_hash_check CHECK (char_length(trimmed_hash) BETWEEN 1 AND 64),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    -- 外した管理者のログインの user_id (社員 ID ではない)。移行では分からないものは NULL
    created_by_user_id UUID NULL,
    -- 「外す前に戻す」の時刻。NULL のものが効いている
    reverted_at TIMESTAMPTZ NULL,
    reverted_by_user_id UUID NULL,
    CONSTRAINT vein_generation_trims_generation_id_fkey FOREIGN KEY (tenant_id, generation_id)
        REFERENCES alc_api.vein_record_generations (tenant_id, id) ON DELETE CASCADE,
    CONSTRAINT vein_generation_trims_employee_id_fkey FOREIGN KEY (tenant_id, employee_id)
        REFERENCES alc_api.employees (tenant_id, id) ON DELETE CASCADE
);

-- 世代ごとに効いている印は 1 つ。付け直しは前のを戻して 1 行足す (戻した跡が履歴)
CREATE UNIQUE INDEX vein_generation_trims_active_key
    ON alc_api.vein_generation_trims (tenant_id, generation_id)
    WHERE reverted_at IS NULL;
CREATE INDEX vein_generation_trims_employee_idx
    ON alc_api.vein_generation_trims (tenant_id, employee_id);

ALTER TABLE alc_api.vein_generation_trims ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.vein_generation_trims FORCE ROW LEVEL SECURITY;
CREATE POLICY vein_generation_trims_tenant ON alc_api.vein_generation_trims
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.vein_generation_trims TO alc_api_app;

-- 3. 世代の備考 (追記だけ。消さず、間違いは取り下げ)
CREATE TABLE alc_api.vein_generation_notes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL,
    generation_id UUID NOT NULL,
    employee_id UUID NOT NULL,
    body TEXT NOT NULL
        CONSTRAINT vein_generation_notes_body_check CHECK (char_length(body) BETWEEN 1 AND 1000),
    -- 検索・集計用。語彙は決まるまで自由
    tags TEXT[] NOT NULL DEFAULT '{}',
    -- 書いたログイン管理者の user_id
    author_user_id UUID NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    retracted_at TIMESTAMPTZ NULL,
    retracted_by_user_id UUID NULL,
    CONSTRAINT vein_generation_notes_generation_id_fkey FOREIGN KEY (tenant_id, generation_id)
        REFERENCES alc_api.vein_record_generations (tenant_id, id) ON DELETE CASCADE,
    CONSTRAINT vein_generation_notes_employee_id_fkey FOREIGN KEY (tenant_id, employee_id)
        REFERENCES alc_api.employees (tenant_id, id) ON DELETE CASCADE
);

CREATE INDEX vein_generation_notes_generation_idx
    ON alc_api.vein_generation_notes (tenant_id, generation_id, created_at);
CREATE INDEX vein_generation_notes_tags_idx
    ON alc_api.vein_generation_notes USING GIN (tags);

ALTER TABLE alc_api.vein_generation_notes ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.vein_generation_notes FORCE ROW LEVEL SECURITY;
CREATE POLICY vein_generation_notes_tenant ON alc_api.vein_generation_notes
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
-- DELETE は渡さない。乗務員・世代を消したときの CASCADE は表の所有者の権限で動く
GRANT SELECT, INSERT, UPDATE ON alc_api.vein_generation_notes TO alc_api_app;

-- 改ざん防止: 取り下げ (retracted_at / retracted_by_user_id を NULL から入れる) のほかは書き換えない。
-- 直接の DELETE も拒む (alc_api_rt には 158 の既定の権限で付くため)。
-- 乗務員・世代の CASCADE の DELETE は、外部キーの動作 (trigger の入れ子) の中なので通す。
CREATE FUNCTION alc_api.prevent_vein_generation_notes_modification()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = alc_api
AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        IF pg_trigger_depth() > 1 THEN
            RETURN OLD;
        END IF;
        RAISE EXCEPTION 'vein_generation_notes cannot be deleted (retract instead)';
    END IF;
    IF OLD.retracted_at IS NULL
        AND (NEW.id, NEW.tenant_id, NEW.generation_id, NEW.employee_id, NEW.body, NEW.tags,
             NEW.author_user_id, NEW.created_at)
            IS NOT DISTINCT FROM
            (OLD.id, OLD.tenant_id, OLD.generation_id, OLD.employee_id, OLD.body, OLD.tags,
             OLD.author_user_id, OLD.created_at)
        AND NEW.retracted_at IS NOT NULL THEN
        RETURN NEW;
    END IF;
    RAISE EXCEPTION 'vein_generation_notes can only be retracted once (tamper prevention)';
END;
$$;

CREATE TRIGGER trg_prevent_vein_generation_notes_update
    BEFORE UPDATE ON alc_api.vein_generation_notes
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_vein_generation_notes_modification();

CREATE TRIGGER trg_prevent_vein_generation_notes_delete
    BEFORE DELETE ON alc_api.vein_generation_notes
    FOR EACH ROW
    EXECUTE FUNCTION alc_api.prevent_vein_generation_notes_modification();
