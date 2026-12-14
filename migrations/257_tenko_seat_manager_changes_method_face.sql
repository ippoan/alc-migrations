-- 運行管理者の交代の記録 (247 tenko_seat_manager_changes) の登録のしかたに「顔認証」(face) を足す
-- Refs ippoan/alc-app#975
--
-- 点呼受付の画面 (alc-app の TenkoItAdminView) で、キーパッドで打った社員番号のあとに顔認証で本人を確かめて
-- 席に登録できるようにする。その登録を社員番号だけの登録 (code) と見分けて残すため、face を許す。
-- 既存の行は変えない (code / card / vein はそのまま許す)。制約の作り直しだけ (232 と同じ形)。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.tenko_seat_manager_changes DROP CONSTRAINT tenko_seat_manager_changes_method_check;
ALTER TABLE alc_api.tenko_seat_manager_changes ADD CONSTRAINT tenko_seat_manager_changes_method_check
    CHECK (method IN ('code', 'card', 'vein', 'face'));
