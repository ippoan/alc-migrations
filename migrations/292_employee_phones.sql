-- 携帯で点呼 (Refs ippoan/alc-app#1237): 本人の携帯の登録 employee_phones と、登録のコードを使い切る関数、
-- 点呼の記録の本人確認の方法 (tenko_sessions.identity_method) の phone (足すだけ)
--
-- employee_phones:
--   * 1 行 = 携帯 1 台の登録。1 人が何台でも登録できるので、人ごとの一意の制約は付けない
--   * 管理者が QR を出すと registered_at が空の行ができ、本人の携帯がコードを読むと埋まる
--   * code_hash は 1 回限りのコードの SHA-256 (hex)。平文のコードは保存しない
--   * label は携帯の機種名。コードを読んだときに入る (それまで NULL)
--   * 携帯の鍵は置かない (worker が会社と行の id から導く)
--   * 登録の削除は行の DELETE (印で残さない)。社員・会社が消えたら一緒に消える (ON DELETE CASCADE)
--   * 社員への外部キーは (tenant_id, employee_id) の複合 (employees の UNIQUE (tenant_id, id) は 172)。
--     別のテナントの社員を指せないようにするため
--   * RLS は ENABLE のみで FORCE は付けない: employee_phone_claim (SECURITY DEFINER) が所有者として、
--     会社の決まる前に行を引くため (前例は 173・202・239・248・253。FORCE が在ると所有者にもポリシーが掛かり、
--     コードが在っても 0 行になる。238・272 で直した不具合と同じ型)。実行用ロール alc_api_rt は所有者でないので
--     RLS は効く
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.employee_phones (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    employee_id UUID NOT NULL,
    label TEXT CHECK (char_length(label) BETWEEN 1 AND 64),
    code_hash TEXT NOT NULL UNIQUE CHECK (code_hash ~ '^[0-9a-f]{64}$'),
    code_expires_at TIMESTAMPTZ NOT NULL,
    registered_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    FOREIGN KEY (tenant_id, employee_id) REFERENCES alc_api.employees(tenant_id, id) ON DELETE CASCADE
);
CREATE INDEX employee_phones_employee_idx ON alc_api.employee_phones (tenant_id, employee_id);

ALTER TABLE alc_api.employee_phones ENABLE ROW LEVEL SECURITY;
CREATE POLICY employee_phones_tenant ON alc_api.employee_phones
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.employee_phones TO alc_api_app;

-- 登録のコードを使い切る。コードだけでは会社が分からない (会社をまたいで引く) ので SECURITY DEFINER。
-- まだ読まれていない・期限内のコードなら、登録済みにして 1 行を返す。無い・使用済み・期限切れはどれも 0 行
-- (呼び手は区別できない)。条件付きの UPDATE 1 文なので、同時に 2 回呼んでも、後の 1 回は行のロックを待った後に
-- registered_at を見直して 0 行になる。
CREATE FUNCTION alc_api.employee_phone_claim(p_code_hash TEXT, p_label TEXT)
RETURNS TABLE (tenant_id UUID, phone_id UUID)
LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path = alc_api AS $$
    UPDATE alc_api.employee_phones ep
       SET registered_at = now(), label = p_label
     WHERE ep.code_hash = p_code_hash
       AND ep.registered_at IS NULL
       AND ep.code_expires_at > now()
    RETURNING ep.tenant_id, ep.id;
$$;
REVOKE ALL ON FUNCTION alc_api.employee_phone_claim(TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION alc_api.employee_phone_claim(TEXT, TEXT) TO alc_api_app, alc_api_rt;

-- identity_method に phone (机に置いた本人の携帯) を足す。制約の作り直しだけ (289 と同じ形)。
-- 既存の 5 つはそのままなので、既存の行・いまの worker は変わらない。
-- 159 の CHECK は名前を付けていないので、DB の既定の名前 (tenko_sessions_identity_method_check)。
-- 名前が違えば古い制約が残って phone を弾くので、IF EXISTS は付けずに落とす。
ALTER TABLE alc_api.tenko_sessions DROP CONSTRAINT tenko_sessions_identity_method_check;
ALTER TABLE alc_api.tenko_sessions ADD CONSTRAINT tenko_sessions_identity_method_check
    CHECK (identity_method IS NULL
           OR identity_method IN ('license', 'ic_card', 'remote_punch', 'nfc_card', 'manual', 'phone'));

COMMENT ON COLUMN alc_api.tenko_sessions.identity_method IS
    '運転者の本人確認の方法 (端末の自己申告。認可の判断には使わない)。license = 運転免許証の読み取り / ic_card = その端末に繋いだ機体で読んだ社員証の IC カードの打刻から始めた / remote_punch = 別の端末の打刻の案内から始めた / nfc_card = 免許証以外のカードの読み取り / manual = 手入力 / phone = 机に置いた本人の携帯 (employee_phones) / NULL = 記録なし。運行管理者の判定の確認の方法 (manager_judgment_method) とは別';
