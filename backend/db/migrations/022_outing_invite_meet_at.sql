-- 邀约约定的见面时间。旧邀约没有这一项。

alter table outing_invites
  add column if not exists meet_at timestamptz;
