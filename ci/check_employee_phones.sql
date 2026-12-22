-- CI の replay job 専用の検査 (migration 292)。crate には含めない。
--
-- 実行用ロール alc_api_rt (どちらの軸でも表の所有者でない) から、
--   * employee_phone_claim が、会社の文脈なしで、期限内のコードを 1 回だけ使い切ること
--     (2 回目・期限切れ・無いコードは 0 行)
--   * 他社の登録が見えない・変えられない・消せないこと。他社の社員を指す登録は作れないこと
--   * 社員の行が消えたら登録も消えること
-- と、tenko_sessions.identity_method の CHECK に phone が入り、知らない語は入らないことを確かめる。
-- 1 transaction で流して ROLLBACK するので、DB には何も残らない。id はその場で作る (実在の id は書かない)。
--
--   psql -v ON_ERROR_STOP=1 -f ci/check_employee_phones.sql

\set ON_ERROR_STOP on
SET plpgsql.check_asserts = on;

BEGIN;

SELECT set_config('chk.a', gen_random_uuid()::TEXT, true), set_config('chk.b', gen_random_uuid()::TEXT, true),
       set_config('chk.emp_a', gen_random_uuid()::TEXT, true), set_config('chk.emp_b', gen_random_uuid()::TEXT, true) \gset chk_

INSERT INTO alc_api.tenants (id, name)
VALUES (current_setting('chk.a')::UUID, 'ci phones a'), (current_setting('chk.b')::UUID, 'ci phones b');
INSERT INTO alc_api.employees (id, tenant_id, name)
VALUES (current_setting('chk.emp_a')::UUID, current_setting('chk.a')::UUID, 'ci a'),
       (current_setting('chk.emp_b')::UUID, current_setting('chk.b')::UUID, 'ci b');
-- a は期限内 2 行 (1 人が 2 台) と期限切れ 1 行、b は期限内 1 行
INSERT INTO alc_api.employee_phones (tenant_id, employee_id, code_hash, code_expires_at)
VALUES (current_setting('chk.a')::UUID, current_setting('chk.emp_a')::UUID, repeat('a', 64), now() + interval '10 minutes'),
       (current_setting('chk.a')::UUID, current_setting('chk.emp_a')::UUID, repeat('b', 64), now() + interval '10 minutes'),
       (current_setting('chk.a')::UUID, current_setting('chk.emp_a')::UUID, repeat('c', 64), now() - interval '1 second'),
       (current_setting('chk.b')::UUID, current_setting('chk.emp_b')::UUID, repeat('d', 64), now() + interval '10 minutes');

SET LOCAL ROLE alc_api_rt;

DO $$
DECLARE
    a CONSTANT UUID := current_setting('chk.a')::UUID;
    b CONSTANT UUID := current_setting('chk.b')::UUID;
    emp_b CONSTANT UUID := current_setting('chk.emp_b')::UUID;
    v_tenant UUID;
    v_phone UUID;
    n BIGINT;
BEGIN
    -- 会社の文脈なし: 関数でだけ引ける。表は見えない
    SELECT count(*) INTO n FROM alc_api.employee_phones;
    ASSERT n = 0, '会社の文脈なしで表が見えた';
    SELECT c.tenant_id, c.phone_id INTO v_tenant, v_phone FROM alc_api.employee_phone_claim(repeat('a', 64), 'ci model') c;
    ASSERT v_tenant = a AND v_phone IS NOT NULL, '期限内のコードで行が返らない';
    SELECT count(*) INTO n FROM alc_api.employee_phone_claim(repeat('a', 64), 'ci second');
    ASSERT n = 0, '2 回目に行が返った';
    SELECT count(*) INTO n FROM alc_api.employee_phone_claim(repeat('c', 64), 'ci expired');
    ASSERT n = 0, '期限切れで行が返った';
    SELECT count(*) INTO n FROM alc_api.employee_phone_claim(repeat('f', 64), 'ci none');
    ASSERT n = 0, '無いコードで行が返った';

    -- 会社 a から
    PERFORM set_config('app.current_tenant_id', a::TEXT, true);
    SELECT count(*) INTO n FROM alc_api.employee_phones;
    ASSERT n = 3, '自社の 3 行が見えない、または他社の行が見えた';
    SELECT count(*) INTO n FROM alc_api.employee_phones
     WHERE id = v_phone AND registered_at IS NOT NULL AND label = 'ci model';
    ASSERT n = 1, '登録の時刻と機種名が入っていない、または 2 回目に上書きされた';
    SELECT count(*) INTO n FROM alc_api.employee_phones WHERE registered_at IS NULL AND label IS NULL;
    ASSERT n = 2, '使っていない行・期限切れの行が変わった';
    UPDATE alc_api.employee_phones SET label = 'x' WHERE tenant_id = b;
    GET DIAGNOSTICS n = ROW_COUNT;
    ASSERT n = 0, '他社の行を変えられた';
    DELETE FROM alc_api.employee_phones WHERE tenant_id = b;
    GET DIAGNOSTICS n = ROW_COUNT;
    ASSERT n = 0, '他社の行を消せた';
    BEGIN
        INSERT INTO alc_api.employee_phones (tenant_id, employee_id, code_hash, code_expires_at)
        VALUES (a, emp_b, repeat('e', 64), now());
        RAISE EXCEPTION '他社の社員を指す登録が作れた';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;
    DELETE FROM alc_api.employee_phones WHERE id = v_phone;
    GET DIAGNOSTICS n = ROW_COUNT;
    ASSERT n = 1, '自社の行を消せない';
END
$$;

RESET ROLE;

DO $$
DECLARE
    a CONSTANT UUID := current_setting('chk.a')::UUID;
    emp_a CONSTANT UUID := current_setting('chk.emp_a')::UUID;
BEGIN
    ASSERT (SELECT count(*) FROM alc_api.employee_phones WHERE tenant_id = current_setting('chk.b')::UUID) = 1,
        '他社の行が残っていない';

    INSERT INTO alc_api.tenko_sessions (tenant_id, employee_id, tenko_type, identity_method)
    VALUES (a, emp_a, 'normal', 'phone'), (a, emp_a, 'normal', 'license'), (a, emp_a, 'normal', NULL);
    BEGIN
        INSERT INTO alc_api.tenko_sessions (tenant_id, employee_id, tenko_type, identity_method)
        VALUES (a, emp_a, 'normal', 'face');
        RAISE EXCEPTION '知らない identity_method が入った';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    DELETE FROM alc_api.tenko_sessions WHERE tenant_id = a;

    DELETE FROM alc_api.employees WHERE id = emp_a;
    ASSERT (SELECT count(*) FROM alc_api.employee_phones WHERE tenant_id = a) = 0, '社員を消しても登録が残った';
END
$$;

ROLLBACK;
