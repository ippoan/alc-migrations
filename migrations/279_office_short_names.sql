-- 社員の部門コード (employees.department_code) と、営業所の略称 (office_short_names) (足すだけ)
--
-- employees.department_code: 一番星の 社員ﾏｽﾀ.部門C。department (274、部門名) と同じ同期
-- (nuxt-dtako-admin の relay → alc-people-worker) が埋める。部門名は変わる・同じ営業所でも書き方が
-- 2 通りあるので、略称はコードで結ぶ。NULL は「部門が分からない・付いていない」。
--
-- office_short_names: 営業所の略称。鍵 (source, code) は tenko_office_sources (231) と同じ:
--   * source = 'ichiban_dept': code は一番星の 部門C
--   * source = 'dtako_office': code は dtako_offices.office_cd
-- 点呼の営業所 (tenko_offices、205) に結び付いていない部門にも付けられるように、231 とは別の表にする。
-- 別々のコードに同じ略称を付けてよい (一意にしない)。読み書きは alc-tenko-worker。
-- 一番星・dtako_offices へは外部キーを張らない (231 と同じ。コードで持ち、取り込み側に縛られないため)。
--
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.employees ADD COLUMN department_code TEXT;

CREATE TABLE alc_api.office_short_names (
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    source TEXT NOT NULL CHECK (source IN ('ichiban_dept', 'dtako_office')),
    code TEXT NOT NULL CHECK (btrim(code) <> ''),
    short_name TEXT NOT NULL CHECK (char_length(short_name) BETWEEN 1 AND 20),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (tenant_id, source, code)
);

ALTER TABLE alc_api.office_short_names ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.office_short_names FORCE ROW LEVEL SECURITY;
CREATE POLICY office_short_names_tenant ON alc_api.office_short_names
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.office_short_names TO alc_api_app;
