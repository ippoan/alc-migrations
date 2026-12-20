-- 携帯への電話の着信履歴に、かけてきた社員を残す (足すだけ)
--
-- * employee_id: 相手の番号から分かった社員 (alc-tenko-worker が、記録したときに LINE WORKS のメンバーの番号と
--   bp_notify_settings の結び付きで引く)。分からない・1 人に決まらないときは NULL。記録した時点の人なので、
--   後で番号の持ち主が変わっても過去の行は変えない
-- * 着信を消したら、番号・名前・メモと同じく値ごと消す (誰からの着信かを残さない)
--
-- FK は tenant を含む複合 (172 の規約)。社員の行が消えたら employee_id だけを NULL に戻す。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.phone_calls
    ADD COLUMN employee_id UUID NULL,
    ADD CONSTRAINT phone_calls_employee_fkey FOREIGN KEY (tenant_id, employee_id)
        REFERENCES alc_api.employees (tenant_id, id) ON DELETE SET NULL (employee_id),
    ADD CONSTRAINT phone_calls_deleted_employee_check CHECK (deleted_at IS NULL OR employee_id IS NULL);
