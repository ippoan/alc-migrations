-- 端末 ID がハイフン形 (alarm-<16 進>) で保存された「本を抜いた記録」を元に戻す (reverted_at を入れる。行は消さない。Refs ippoan/alc-app#745)
--
-- 端末の X-Device-Id はコロン形 (alarm:<16 進>) で、配信は device_id の完全一致で引くので、ハイフン形の行はどの端末にも効いていない。
-- それでも管理画面の「端末」欄には別の端末として出て紛らわしい。alc-vein-worker は新しく受け取る ID をコロン形にそろえるように
-- なった (alc-vein-worker#74) ので、残っているのは以前に保存された行だけ。画面の「元に戻す」と同じ形 (reverted_at = now()) で閉じる。
-- 効いていなかった行なので、照合の結果は変わらない。
--
-- 表は FORCE RLS で、本番は表の所有者が流すのでポリシーが掛かり、テナントを設定しない文には行が見えない。
-- この transaction の中だけ FORCE を外して戻す (214 と同じ形)。

SET LOCAL lock_timeout = '10s';

ALTER TABLE alc_api.vein_record_trims NO FORCE ROW LEVEL SECURITY;
UPDATE alc_api.vein_record_trims
   SET reverted_at = now()
 WHERE reverted_at IS NULL
   AND device_id ~ '^alarm-[0-9A-Fa-f]+$';
ALTER TABLE alc_api.vein_record_trims FORCE ROW LEVEL SECURITY;
