-- 点呼簿の毎朝のメールが 1 通も出ない真因の修正 (Refs ohishi-exp/nuxt-tenko-book#1, follow-up to migration 237)
--
-- 237 で SECURITY DEFINER 関数 `list_tenko_book_mail_tenants()` を入れたが、099 で
-- notify_groups と notify_recipient_groups に `FORCE ROW LEVEL SECURITY` が掛かっているため
-- **テーブル所有者 (= SECURITY DEFINER 関数の実行ロール) にも RLS が適用され**、定時のバッチが
-- 呼ぶ nil のテナントの文脈では両表の行が 1 行も見えず、関数は常に 0 件を返していた
-- (worker のログ: "morning-mail: tenants=0 sent=0 failed=0")。
--
-- 118 (notify_line_configs) ・ 119 (notify_recipients) と同じ根治: FORCE を外すと、所有者として
-- 実行される SECURITY DEFINER 関数がテナントを横断して「点呼簿」グループを持つ会社を引ける
-- (= 定時のバッチの本来の意図)。関数が返すのは tenant_id だけで、宛先の中身は従来どおり
-- テナントの transaction の中で RLS 越しに読む。
--
-- app ロール (`alc_api_app` / `alc_api_rt`, NOBYPASSRLS, テーブル非所有者) には RLS が引き続き
-- 適用されるため、通常のテナントごとの CRUD のテナント分離は維持される。
ALTER TABLE alc_api.notify_groups NO FORCE ROW LEVEL SECURITY;
ALTER TABLE alc_api.notify_recipient_groups NO FORCE ROW LEVEL SECURITY;
