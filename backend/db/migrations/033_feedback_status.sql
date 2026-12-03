-- 后台手动标注工单进度。新工单默认未查看。

alter table feedback_tickets
  add column if not exists status text not null default 'unseen'
  check (status in ('unseen', 'seen', 'unhandled', 'handled', 'unreplied', 'replied'));
