-- 携帯の中の Suica を、携帯の登録 employee_phones に結んで覚える (足すだけ。Refs ippoan/alc-app#1250)
--
-- companion_card_hash: 携帯をかざしたときに一緒に読める交通系 IC の印。会社の id とカードの番号から作った
--   SHA-256 (hex)。番号そのものは置かない。覚えていない間は NULL
--   * これだけが読めた回に、未登録のカードとして打刻を残さず「携帯をもう一度」と案内するために使う
--   * 本人の IC カードとして登録 (timecard_cards) されたカードには使わない (呼び手が先に台帳を見る)
--   * 携帯の登録を消すと行ごと消えるので、その Suica は普通のカードに戻る
--
-- 既存の行は NULL のまま。RLS・権限は表のもの (292) がそのまま効く。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.employee_phones
    ADD COLUMN companion_card_hash TEXT CHECK (companion_card_hash ~ '^[0-9a-f]{64}$');
CREATE INDEX employee_phones_companion_card_idx ON alc_api.employee_phones (tenant_id, companion_card_hash)
    WHERE companion_card_hash IS NOT NULL;
