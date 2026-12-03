-- 区分意见是从 App 还是官网寄来的。

alter table feedback_tickets
  add column if not exists source text not null default 'website'
  check (source in ('app', 'website'));
