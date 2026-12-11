-- 指静脈の基の記録 (vein_templates) から本を抜いた跡と、元の記録の退避 (足すだけ。Refs ippoan/alc-app#745)
--
-- 端末ごとに本を抜く (vein_record_trims、224) と、抜いた記録はその端末にしか配られず、端末の数だけ打つ必要がある。
-- 基の記録 (template_format = 'module') を、本を抜いた後の記録に書き換えれば、配信 (基を読む) は全端末に自動で効く。
-- 書き換える前の記録をこの表の列へ退避し、「元に戻す」で書き戻せるようにする。
--
-- 履歴表ではなく列にした理由: 基は 1 人 1 行 (UNIQUE (tenant_id, employee_id)) で、退避する元の記録も 1 つで足りる。
-- 抜き直すときは退避してある元の記録から組み直すので、元は 1 つしか持たない (二重に抜かない)。
-- 元に戻せば列は NULL に戻る (誰がいつ抜いたかは、抜いている間だけ持つ)。
-- 新しい表を作らないので RLS・GRANT は要らない (表単位の GRANT と tenant_isolation_vein_templates が列にも効く)。
-- 既存の行・列は変えない (新しい列はすべて NULL 可で、DEFAULT なし = 全行 NULL)。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.vein_templates
    -- 本を抜く前の記録 (base64)。NULL = 抜いていない
    ADD COLUMN original_record TEXT NULL,
    -- 抜いた本の位置 (0 始まり、元の記録の中での順。昇順)
    ADD COLUMN base_trimmed_indexes INT[] NULL,
    ADD COLUMN base_trimmed_at TIMESTAMPTZ NULL,
    -- 抜いた管理者のログインの user_id (社員 ID ではない)
    ADD COLUMN base_trimmed_by_user_id UUID NULL;
