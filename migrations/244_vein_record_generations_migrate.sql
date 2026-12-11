-- 今の指静脈の基・端末の記録・印を、世代の表 (243) へ移す (足すだけ。元の表は読むだけで変えない。Refs ippoan/alc-app#745)
--
-- 移行の規則 (1 人ごと)
--   * module 形式の基 (vein_templates) と端末の記録 (vein_device_records) を 1 件ずつ世代にする。chara 形式の行・削除済みの乗務員は移さない。
--   * 基の record は original_record (印で抜く前) があればそれ、無ければ template。端末の記録は record。
--   * 承認済み (approved_at が在る) は approved、無ければ pending。approval_kind は
--       基: 管理者の承認 (approved_by) = admin / 運行管理者 (approved_by_employee_id) = manager / それ以外 = migrated
--       端末の記録: auto_approved = auto / それ以外 = migrated
--   * created_at・source_updated_at = 元の行の updated_at。content_version も同じ (配る版を変えない)。
--     ただし端末の印が付く世代は、その印の created_at (今その端末へ配っている版)。
--   * 番号は人ごとに元の updated_at の古い順 (同時刻は基が先)。
--     例外: 今効いている印のうち一番新しい印を載せた世代が承認済みなら、承認済みの中で一番新しくする
--     (印が配る世代から外れて、外した枚がまた配られるのを防ぐ)。
--   * 基の印 (original_record あり) = その基の世代に印 1 件。端末の印は、今その (人, 端末) へ配っている記録の世代に付ける
--     (自分の端末の承認済みの記録 → 基を登録した端末なら基 → 他の端末の最新が基より新しければそれ → 基)。
--     戻した印 (reverted) は履歴として移す。1 世代に効く印が 2 つ以上なら新しい方だけ移す。
--   * 備考は書かない。端末の除外 (vein_device_exclusions)・端末の履歴・同期の報告は端末鍵のまま触らない。
--
-- 何度流しても増えない (関数 migrate_vein_record_generations は idempotent)。元の行 (source_kind / source_id / source_updated_at) が
-- 同じ世代は作り直さず、新しい版の行や新しく増えた行だけを、その人の最大の番号の次から足す。
-- 表は FORCE RLS で (vein_templates だけ元から FORCE でない)、本番は表の所有者が流すのでポリシーが掛かる。
-- 関数の中だけ FORCE を外し、元の状態に戻す (242・214 と同じ形)。
-- 関数は表の所有者しか実行できない (PUBLIC から REVOKE)。

SET LOCAL lock_timeout = '10s';

CREATE FUNCTION alc_api.migrate_vein_record_generations()
RETURNS INT
LANGUAGE plpgsql
SET search_path = alc_api
AS $$
DECLARE
    v_gens INT;
    v_trims INT;
    v_tbl TEXT;
    -- FORCE を外す前の状態 (vein_templates は元から FORCE でない。戻すのは元の状態)
    v_forced TEXT[];
BEGIN
    SELECT coalesce(array_agg(c.relname ORDER BY c.relname), '{}') INTO v_forced
      FROM pg_class c
     WHERE c.relnamespace = 'alc_api'::regnamespace AND c.relforcerowsecurity
       AND c.relname IN ('vein_templates', 'vein_device_records', 'vein_record_trims',
                         'vein_record_generations', 'vein_generation_trims');
    FOREACH v_tbl IN ARRAY v_forced LOOP
        EXECUTE format('ALTER TABLE alc_api.%I NO FORCE ROW LEVEL SECURITY', v_tbl);
    END LOOP;

    -- 1. 元の行 (基と端末の記録)
    CREATE TEMP TABLE _vg_src ON COMMIT DROP AS
    SELECT t.tenant_id, t.employee_id, t.is_dev,
           'base'::TEXT AS kind, 0 AS kind_order, t.id::TEXT AS sid, t.updated_at,
           coalesce(t.original_record, t.template) AS record,
           t.registered_device_id AS device_id,
           (t.approved_at IS NOT NULL) AS approved,
           t.approved_at,
           CASE WHEN t.approved_by IS NOT NULL THEN 'admin'
                WHEN t.approved_by_employee_id IS NOT NULL THEN 'manager'
                ELSE 'migrated' END AS approval_kind,
           t.approved_by AS approved_by_user_id,
           t.approved_by_employee_id
      FROM alc_api.vein_templates t
      JOIN alc_api.employees e ON e.id = t.employee_id AND e.tenant_id = t.tenant_id
     WHERE t.template_format = 'module' AND e.deleted_at IS NULL
    UNION ALL
    SELECT d.tenant_id, d.employee_id, coalesce(b.is_dev, false),
           'device', 1, d.id::TEXT, d.updated_at,
           d.record,
           d.device_id,
           (d.approved_at IS NOT NULL),
           d.approved_at,
           CASE WHEN d.auto_approved THEN 'auto' ELSE 'migrated' END,
           NULL::UUID,
           d.approved_by_employee_id
      FROM alc_api.vein_device_records d
      JOIN alc_api.employees e ON e.id = d.employee_id AND e.tenant_id = d.tenant_id
      LEFT JOIN alc_api.vein_templates b ON b.tenant_id = d.tenant_id AND b.employee_id = d.employee_id
     WHERE e.deleted_at IS NULL;

    -- 2. 印の候補 (付ける世代 = 元の行)。
    --    端末の印の付け先は pick_for_device と同じ順 (配る対象になる端末の記録は承認済みだけ)。
    CREATE TEMP TABLE _vg_trim ON COMMIT DROP AS
    WITH base_trims AS (
        SELECT s.tenant_id, s.employee_id, s.kind AS skind, s.sid AS ssid, 'base'::TEXT AS trim_origin,
               t.base_trimmed_indexes AS removed_indexes, t.template AS trimmed_record,
               coalesce(t.base_trimmed_at, t.updated_at) AS created_at,
               t.base_trimmed_by_user_id AS created_by_user_id, NULL::TIMESTAMPTZ AS reverted_at
          FROM alc_api.vein_templates t
          JOIN _vg_src s ON s.kind = 'base' AND s.sid = t.id::TEXT
         WHERE t.original_record IS NOT NULL
    ), device_trims AS (
        SELECT r.tenant_id, r.employee_id,
               CASE WHEN own.sid IS NOT NULL THEN 'device'
                    WHEN b.device_id IS NOT DISTINCT FROM r.device_id THEN 'base'
                    WHEN oth.sid IS NOT NULL AND oth.updated_at > b.updated_at THEN 'device'
                    ELSE 'base' END AS skind,
               CASE WHEN own.sid IS NOT NULL THEN own.sid
                    WHEN b.device_id IS NOT DISTINCT FROM r.device_id THEN b.sid
                    WHEN oth.sid IS NOT NULL AND oth.updated_at > b.updated_at THEN oth.sid
                    ELSE b.sid END AS ssid,
               'device'::TEXT AS trim_origin,
               r.removed_indexes, r.trimmed_record, r.created_at, r.created_by_user_id, r.reverted_at
          FROM alc_api.vein_record_trims r
          JOIN _vg_src b ON b.tenant_id = r.tenant_id AND b.employee_id = r.employee_id AND b.kind = 'base'
          LEFT JOIN _vg_src own ON own.tenant_id = r.tenant_id AND own.employee_id = r.employee_id
                               AND own.kind = 'device' AND own.approved AND own.device_id = r.device_id
          LEFT JOIN LATERAL (
              SELECT x.sid, x.updated_at FROM _vg_src x
               WHERE x.tenant_id = r.tenant_id AND x.employee_id = r.employee_id
                 AND x.kind = 'device' AND x.approved
               ORDER BY x.updated_at DESC, x.sid DESC LIMIT 1
          ) oth ON true
    ), allt AS (
        SELECT * FROM base_trims UNION ALL SELECT * FROM device_trims
    )
    SELECT a.*,
           -- 効いている印は世代ごとに新しい 1 つだけ移す。戻した印は全部移す
           (a.reverted_at IS NULL
            AND row_number() OVER (PARTITION BY a.tenant_id, a.employee_id, a.skind, a.ssid
                                   ORDER BY (a.reverted_at IS NULL) DESC, a.created_at DESC) = 1) AS chosen
      FROM allt a;

    -- 3. 並べ替えの例外: 人ごとに、効いている印のうち一番新しい印の付け先 (承認済みのときだけ)
    CREATE TEMP TABLE _vg_bump ON COMMIT DROP AS
    SELECT DISTINCT ON (c.tenant_id, c.employee_id) c.tenant_id, c.employee_id, c.skind, c.ssid
      FROM _vg_trim c
      JOIN _vg_src s ON s.tenant_id = c.tenant_id AND s.employee_id = c.employee_id
                    AND s.kind = c.skind AND s.sid = c.ssid
     WHERE c.chosen AND s.approved
       -- 初めて移す人だけ (すでに世代が在る人の番号は動かさない)
       AND NOT EXISTS (SELECT 1 FROM alc_api.vein_record_generations g
                        WHERE g.tenant_id = c.tenant_id AND g.employee_id = c.employee_id)
     ORDER BY c.tenant_id, c.employee_id, c.created_at DESC;

    -- 4. 世代を作る。番号はその人の今の最大の次から、並べ替えの鍵の順
    INSERT INTO alc_api.vein_record_generations
        (tenant_id, employee_id, is_dev, generation, record, record_hash, entry_count,
         registered_device_id, status, origin, approval_kind, approved_at,
         approved_by_user_id, approved_by_employee_id, content_version,
         source_kind, source_id, source_updated_at, created_at)
    SELECT k.tenant_id, k.employee_id, k.is_dev,
           coalesce(m.max_gen, 0) + row_number() OVER (
               PARTITION BY k.tenant_id, k.employee_id, k.is_dev
               ORDER BY k.key1, k.key2, k.updated_at, k.kind_order, k.sid),
           k.record,
           -- 配る記録の hash と同じ式 (base64 の文字列の SHA-256 の先頭 6 バイトの 16 進)
           substr(encode(sha256(convert_to(k.record, 'UTF8')), 'hex'), 1, 12),
           -- 外側ヘッダの +0x15 = 記録の件数。読めなければ 0
           CASE WHEN k.record ~ '^[A-Za-z0-9+/]{32}'
                THEN get_byte(decode(substr(k.record, 1, 32), 'base64'), 21) ELSE 0 END,
           k.device_id,
           CASE WHEN k.approved THEN 'approved' ELSE 'pending' END,
           'migrated',
           CASE WHEN k.approved THEN k.approval_kind END,
           k.approved_at, k.approved_by_user_id, k.approved_by_employee_id,
           coalesce(k.trim_version, k.updated_at),
           k.kind, k.sid, k.updated_at, k.updated_at
      FROM (
          SELECT s.*,
                 CASE WHEN bp.ssid IS NOT NULL THEN max(s.updated_at) FILTER (WHERE s.approved)
                          OVER (PARTITION BY s.tenant_id, s.employee_id)
                      ELSE s.updated_at END AS key1,
                 CASE WHEN bp.ssid IS NOT NULL THEN 1 ELSE 0 END AS key2,
                 -- 端末の印が効いている世代は、その端末へ今配っている版 (印を付けた時刻) を引き継ぐ
                 (SELECT c.created_at FROM _vg_trim c
                   WHERE c.tenant_id = s.tenant_id AND c.employee_id = s.employee_id
                     AND c.skind = s.kind AND c.ssid = s.sid
                     AND c.chosen AND c.trim_origin = 'device') AS trim_version
            FROM _vg_src s
            LEFT JOIN _vg_bump bp ON bp.tenant_id = s.tenant_id AND bp.employee_id = s.employee_id
                                 AND bp.skind = s.kind AND bp.ssid = s.sid
           WHERE NOT EXISTS (
                 SELECT 1 FROM alc_api.vein_record_generations g
                  WHERE g.tenant_id = s.tenant_id AND g.source_kind = s.kind
                    AND g.source_id = s.sid AND g.source_updated_at = s.updated_at)
      ) k
      LEFT JOIN (
          SELECT tenant_id, employee_id, is_dev, max(generation) AS max_gen
            FROM alc_api.vein_record_generations
           GROUP BY tenant_id, employee_id, is_dev
      ) m ON m.tenant_id = k.tenant_id AND m.employee_id = k.employee_id AND m.is_dev = k.is_dev;
    GET DIAGNOSTICS v_gens = ROW_COUNT;

    -- 5. 印を付ける。同じ印 (世代・hash・時刻) は 2 度入れない。効いている印は世代に 1 つだけ
    INSERT INTO alc_api.vein_generation_trims
        (tenant_id, generation_id, employee_id, removed_indexes, trimmed_record, trimmed_hash,
         created_at, created_by_user_id, reverted_at)
    SELECT c.tenant_id, g.id, c.employee_id, c.removed_indexes, c.trimmed_record,
           substr(encode(sha256(convert_to(c.trimmed_record, 'UTF8')), 'hex'), 1, 12),
           c.created_at, c.created_by_user_id, c.reverted_at
      FROM _vg_trim c
      JOIN alc_api.vein_record_generations g
        ON g.tenant_id = c.tenant_id AND g.source_kind = c.skind AND g.source_id = c.ssid
       AND g.employee_id = c.employee_id
       AND g.source_updated_at = (SELECT s.updated_at FROM _vg_src s
                                   WHERE s.tenant_id = c.tenant_id AND s.kind = c.skind AND s.sid = c.ssid)
     WHERE (c.reverted_at IS NOT NULL OR c.chosen)
       AND NOT EXISTS (
           SELECT 1 FROM alc_api.vein_generation_trims x
            WHERE x.tenant_id = g.tenant_id AND x.generation_id = g.id
              AND x.created_at = c.created_at
              AND x.trimmed_hash = substr(encode(sha256(convert_to(c.trimmed_record, 'UTF8')), 'hex'), 1, 12))
       AND (c.reverted_at IS NOT NULL OR NOT EXISTS (
           SELECT 1 FROM alc_api.vein_generation_trims x
            WHERE x.tenant_id = g.tenant_id AND x.generation_id = g.id AND x.reverted_at IS NULL));
    GET DIAGNOSTICS v_trims = ROW_COUNT;

    FOREACH v_tbl IN ARRAY v_forced LOOP
        EXECUTE format('ALTER TABLE alc_api.%I FORCE ROW LEVEL SECURITY', v_tbl);
    END LOOP;

    RAISE NOTICE 'migrate_vein_record_generations: 世代 % 件・印 % 件を足した', v_gens, v_trims;
    RETURN v_gens;
END;
$$;

REVOKE ALL ON FUNCTION alc_api.migrate_vein_record_generations() FROM PUBLIC;

SELECT alc_api.migrate_vein_record_generations();
