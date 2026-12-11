-- 世代への移行 (244) のあとに旧い表 (vein_templates・vein_device_records) で変わった分を、世代へ写し直す
-- (足すだけ。元の表は読むだけで変えない。Refs ippoan/alc-app#745)
--
-- 使いどころ: alc-vein-worker の世代版 (W1) を本番へ出す**直前** (新しい版を配信の割合 0% で置いたあと、配信を向ける前) に 1 回だけ流す。
-- 244 を流してから W1 が本番に出るまでの間、本番の旧い版は旧い表を読み書きしている。その間に起きた分を拾う。
-- W1 が出たあとに流すと、旧い表の古い変更が新しい世代の「最新」を奪う (番号は足した順なので) ので、流さない。
--
-- 写す分 (どれも何度流しても同じ。移した行は source_kind / source_id / source_updated_at で見分ける):
--   1. 新しい行・登録し直された行 (updated_at が進んだ行): 244 の関数を再実行して、その人の最大の番号の次から世代にする
--   2. 承認待ちのまま移した世代のうち、旧い表で承認された行: 承認する (承認の方法・時刻・人も写す)
--   3. 旧い表から消えた行 (承認待ちの却下・管理者の削除): その世代を取り消す (revoke_reason = manual)
-- 印 (基の印・端末の印) の付け外しは 244 の再実行 (1) が同じ規則で拾う (印を付けると基の updated_at が進む・端末の印は印の行を足す)。
-- 旧い表の行は消さない・書き換えない (W1 を戻すときのため)。
--
-- 表は FORCE RLS (vein_templates だけ元から FORCE でない)。本番は表の所有者が流すのでポリシーが掛かる。244 と同じく、
-- 関数の中だけ FORCE を外して元の状態に戻す。関数は表の所有者しか実行できない (PUBLIC から REVOKE)。

SET LOCAL lock_timeout = '10s';

CREATE FUNCTION alc_api.sync_vein_record_generations()
RETURNS INT
LANGUAGE plpgsql
SET search_path = alc_api
AS $$
DECLARE
    v_added INT;
    v_approved INT := 0;
    v_revoked INT := 0;
    v_n INT;
    v_tbl TEXT;
    v_forced TEXT[];
BEGIN
    -- 1. 新しい行・変わった行 (244 の関数。自分で FORCE を外して戻す)
    v_added := alc_api.migrate_vein_record_generations();

    SELECT coalesce(array_agg(c.relname ORDER BY c.relname), '{}') INTO v_forced
      FROM pg_class c
     WHERE c.relnamespace = 'alc_api'::regnamespace AND c.relforcerowsecurity
       AND c.relname IN ('vein_templates', 'vein_device_records', 'vein_record_generations');
    FOREACH v_tbl IN ARRAY v_forced LOOP
        EXECUTE format('ALTER TABLE alc_api.%I NO FORCE ROW LEVEL SECURITY', v_tbl);
    END LOOP;

    -- 2. 承認待ちで移した世代が、旧い表で承認された (基)
    UPDATE alc_api.vein_record_generations g
       SET status = 'approved',
           approval_kind = CASE WHEN t.approved_by IS NOT NULL THEN 'admin'
                                WHEN t.approved_by_employee_id IS NOT NULL THEN 'manager'
                                ELSE 'migrated' END,
           approved_at = t.approved_at,
           approved_by_user_id = t.approved_by,
           approved_by_employee_id = t.approved_by_employee_id
      FROM alc_api.vein_templates t
     WHERE g.source_kind = 'base' AND g.source_id = t.id::TEXT AND g.source_updated_at = t.updated_at
       AND g.tenant_id = t.tenant_id AND g.status = 'pending' AND t.approved_at IS NOT NULL;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    v_approved := v_approved + v_n;

    --    同じく端末の記録
    UPDATE alc_api.vein_record_generations g
       SET status = 'approved',
           approval_kind = CASE WHEN d.auto_approved THEN 'auto' ELSE 'migrated' END,
           approved_at = d.approved_at,
           approved_by_employee_id = d.approved_by_employee_id
      FROM alc_api.vein_device_records d
     WHERE g.source_kind = 'device' AND g.source_id = d.id::TEXT AND g.source_updated_at = d.updated_at
       AND g.tenant_id = d.tenant_id AND g.status = 'pending' AND d.approved_at IS NOT NULL;
    GET DIAGNOSTICS v_n = ROW_COUNT;
    v_approved := v_approved + v_n;

    -- 3. 旧い表から消えた行 (却下・削除)。登録し直しは同じ行 (同じ id) の updated_at が進むだけなので、ここには当たらない
    UPDATE alc_api.vein_record_generations g
       SET status = 'revoked', revoked_at = now(), revoke_reason = 'manual'
     WHERE g.source_kind = 'base' AND g.status <> 'revoked'
       AND NOT EXISTS (SELECT 1 FROM alc_api.vein_templates t
                        WHERE t.tenant_id = g.tenant_id AND t.id::TEXT = g.source_id);
    GET DIAGNOSTICS v_n = ROW_COUNT;
    v_revoked := v_revoked + v_n;
    UPDATE alc_api.vein_record_generations g
       SET status = 'revoked', revoked_at = now(), revoke_reason = 'manual'
     WHERE g.source_kind = 'device' AND g.status <> 'revoked'
       AND NOT EXISTS (SELECT 1 FROM alc_api.vein_device_records d
                        WHERE d.tenant_id = g.tenant_id AND d.id::TEXT = g.source_id);
    GET DIAGNOSTICS v_n = ROW_COUNT;
    v_revoked := v_revoked + v_n;

    FOREACH v_tbl IN ARRAY v_forced LOOP
        EXECUTE format('ALTER TABLE alc_api.%I FORCE ROW LEVEL SECURITY', v_tbl);
    END LOOP;

    RAISE NOTICE 'sync_vein_record_generations: 世代 % 件を足し・% 件を承認し・% 件を取り消した', v_added, v_approved, v_revoked;
    RETURN v_added + v_approved + v_revoked;
END;
$$;

REVOKE ALL ON FUNCTION alc_api.sync_vein_record_generations() FROM PUBLIC;

SELECT alc_api.sync_vein_record_generations();
