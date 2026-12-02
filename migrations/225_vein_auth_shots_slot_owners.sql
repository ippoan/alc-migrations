-- 指静脈の認証ログに、静脈の層と指紋互換の層が当てた枠の持ち主を残す (足すだけ。Refs ippoan/alc-app-s3#352)
--
-- 211 で残した module_fv_slot / module_fp_slot はモジュールの中の枠 ID で、どの乗務員の枠かは端末 (PC) の
-- 対応表にしか無い。日報の「照合で 2 つの層が割れた回」に枠の番号しか出せず、誰の登録と似ているのか読めなかった。
-- 照合のたびに PC が対応表で引いた持ち主の乗務員 ID を送る。対応表に無い枠・古い端末は NULL。
-- 記録のための列なので FK は張らない (乗務員を消しても認証ログは残す。日報は employees と突き合わせて名前を出す)。
ALTER TABLE alc_api.vein_auth_shots
    ADD COLUMN module_fv_employee_id UUID NULL,
    ADD COLUMN module_fp_employee_id UUID NULL;
