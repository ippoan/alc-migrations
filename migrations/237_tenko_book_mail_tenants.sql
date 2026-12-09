-- 点呼簿の毎朝のメールの宛先がある会社を引く関数 (足すだけ。Refs ohishi-exp/nuxt-tenko-book#1)
--
-- 点呼簿は、毎朝 (定時) に前日の点呼簿を notify のグループ「点呼簿」へメールで送る (rust-tenko-book-worker の
-- 定時実行)。定時のバッチにはログインした人がいないので、テナントを横断して「送る会社」を引く口が要る。
--
-- list_tenko_book_mail_tenants() は、グループ「点呼簿」に、有効 (enabled) でメールアドレスが空でない宛先を
-- 1 人以上持つテナントの tenant_id だけを重複なしで返す。宛先の中身 (名前・メールアドレス) も点呼簿の中身も
-- 返さない (中身はテナントの transaction の中で RLS 越しに読む)。グループと宛先は同じテナントのものだけを結ぶ。
CREATE FUNCTION alc_api.list_tenko_book_mail_tenants()
RETURNS SETOF UUID
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = alc_api AS $$
    SELECT DISTINCT g.tenant_id
      FROM alc_api.notify_groups g
      JOIN alc_api.notify_recipient_groups m ON m.group_id = g.id
      JOIN alc_api.notify_recipients r ON r.id = m.recipient_id AND r.tenant_id = g.tenant_id
     WHERE g.name = '点呼簿'
       AND r.enabled
       AND r.email IS NOT NULL
       AND btrim(r.email) <> '';
$$;
REVOKE ALL ON FUNCTION alc_api.list_tenko_book_mail_tenants() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION alc_api.list_tenko_book_mail_tenants() TO alc_api_app, alc_api_rt;
