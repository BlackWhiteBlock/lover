-- 并发邀约上限改由接口层计数校验（待回应 ≤3、已答应待完成 ≤3），移除单 pending 唯一索引
drop index if exists outing_invites_one_pending_idx;

-- 邀约自身的完成时间：未创建时光草稿的邀约可直接在卡片上标记完成；
-- 存量已完成的时光回填到邀约上，保证完成态只有一个权威来源
alter table outing_invites add column if not exists completed_at timestamptz;

update outing_invites i set completed_at = m.outing_completed_at
from media_items m
where m.id = i.media_item_id
  and m.outing_completed_at is not null
  and i.completed_at is null;