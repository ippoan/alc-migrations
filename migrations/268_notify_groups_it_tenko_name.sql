-- 通知のグループ「点呼通知」の名前を「IT点呼通知」に変える (全テナント。データだけで、表の形は変えない)
-- 名前は (tenant_id, name) で一意。同じテナントに「IT点呼通知」が既に在るときは、名前を変えると一意に当たるので、
-- 旧名の行のメンバーを新名の行へ移し (重複は除く)、旧名の行を消す (メンバーの行は CASCADE で消える)。
-- それ以外のテナントは名前を変えるだけ (グループの id は変わらないので、メンバーはそのまま)。
-- 2 回流しても、2 回目は旧名の行が無いので何もしない。
--
-- notify_groups / notify_recipient_groups は 238 で FORCE ROW LEVEL SECURITY を外してあるので、
-- 表の所有者として流れる migration には RLS が掛からず、全テナントの行に効く。

SET LOCAL lock_timeout = '10s';

-- 1. 新名の行が既に在るテナント: 旧名の行のメンバーを新名の行へ移す (既に居る人は飛ばす)
INSERT INTO alc_api.notify_recipient_groups (group_id, recipient_id, created_at)
SELECT n.id, m.recipient_id, m.created_at
  FROM alc_api.notify_groups o
  JOIN alc_api.notify_groups n
    ON n.tenant_id = o.tenant_id
   AND n.name = 'IT点呼通知'
  JOIN alc_api.notify_recipient_groups m
    ON m.group_id = o.id
 WHERE o.name = '点呼通知'
ON CONFLICT (group_id, recipient_id) DO NOTHING;

-- 2. そのテナントの旧名の行を消す
DELETE FROM alc_api.notify_groups o
 WHERE o.name = '点呼通知'
   AND EXISTS (
       SELECT 1
         FROM alc_api.notify_groups n
        WHERE n.tenant_id = o.tenant_id
          AND n.name = 'IT点呼通知'
   );

-- 3. 残り (新名の行が無いテナント) は名前を変えるだけ
UPDATE alc_api.notify_groups
   SET name = 'IT点呼通知',
       updated_at = NOW()
 WHERE name = '点呼通知';
