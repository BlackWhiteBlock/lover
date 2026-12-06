-- 记录邀约的答应时间：邀请记录据此区分「答应后取消」与「未答应就取消」，
-- 前者作为两人曾计划同行的留痕保留在记录里，后者不展示。
alter table outing_invites add column if not exists accepted_at timestamptz;