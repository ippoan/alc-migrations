-- 社員アプリの状態を、携帯の登録 employee_phones に 1 件だけ持つ (足すだけ。Refs ippoan/alc-app#1250)
--
-- app_status: アプリを開いたときに携帯が自分で知らせる状態。最新の 1 件で上書きし、履歴は残さない
--   * 中身は worker が決めた項目だけ (アプリの版・Android の版・ユーザー補助と許可のオン・オフ)
--   * 携帯の自己申告。管理者の一覧に出すためだけに使い、認可・本人確認の判断には使わない
-- app_status_at: 受けた時刻 (サーバーの時計)。まだ届いていなければ両方 NULL
--
-- 携帯の登録を消すと行ごと消える。RLS・権限は表のもの (292) がそのまま効く。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.employee_phones
    ADD COLUMN app_status JSONB
        CHECK (jsonb_typeof(app_status) = 'object' AND octet_length(app_status::text) <= 1024),
    ADD COLUMN app_status_at TIMESTAMPTZ,
    ADD CONSTRAINT employee_phones_app_status_pair CHECK ((app_status IS NULL) = (app_status_at IS NULL));
