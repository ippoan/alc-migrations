-- 乗務員の所属を点呼の営業所に変換する対応表 (足すだけ)
--
-- 点呼簿 (rust-tenko-book-worker) は、点呼簿を点呼の営業所 (tenko_offices、205) ごとの表に分ける。
-- 乗務員の所属は一番星の部門と、デジタコの営業所の両方から取り、この表で点呼の営業所に変換する。
-- 読み書きは rust-tenko-book-worker (登録画面は nuxt-tenko-book)。
--
-- * source = 'ichiban_dept': code は一番星の 部門C
-- * source = 'dtako_office': code は dtako_offices.office_cd (テナント内で一意、054)。
--   dtako_offices.id ではない。運行が持つのは office_id (UUID) なので、読む側は office_id → office_cd に引き直す
-- * 1 つのコードは 1 営業所 (主キー)。1 つの営業所に複数のコードを付けられる。営業所を消すと対応も消える
--
-- 一番星・dtako_offices へは外部キーを張らない (コードで持ち、取り込み側に縛られないため。206 と同じ)。
-- tenko_offices への外部キーは (tenant_id, 列) の複合 (172)。
-- GRANT ON ALL TABLES は既存表のスナップショットなので新表に効かない。alc_api_rt へは 158 の
-- ALTER DEFAULT PRIVILEGES で付くので書かない。

SET LOCAL lock_timeout = '10s';

CREATE TABLE alc_api.tenko_office_sources (
    tenant_id UUID NOT NULL REFERENCES alc_api.tenants(id) ON DELETE CASCADE,
    source TEXT NOT NULL CHECK (source IN ('ichiban_dept', 'dtako_office')),
    code TEXT NOT NULL CHECK (btrim(code) <> ''),
    office_id UUID NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (tenant_id, source, code),
    CONSTRAINT tenko_office_sources_office_id_fkey FOREIGN KEY (tenant_id, office_id)
        REFERENCES alc_api.tenko_offices (tenant_id, id) ON DELETE CASCADE
);
CREATE INDEX idx_tenko_office_sources_office
    ON alc_api.tenko_office_sources (tenant_id, office_id);

ALTER TABLE alc_api.tenko_office_sources ENABLE ROW LEVEL SECURITY;
ALTER TABLE alc_api.tenko_office_sources FORCE ROW LEVEL SECURITY;
CREATE POLICY tenko_office_sources_tenant ON alc_api.tenko_office_sources
    USING (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID)
    WITH CHECK (tenant_id = NULLIF(current_setting('app.current_tenant_id', true), '')::UUID);
GRANT SELECT, INSERT, UPDATE, DELETE ON alc_api.tenko_office_sources TO alc_api_app;
