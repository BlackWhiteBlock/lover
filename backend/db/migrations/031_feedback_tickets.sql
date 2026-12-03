-- 官网「如果你有好的想法」寄来的意见。只留称呼、联系方式和正文，供后台查询。

create table if not exists feedback_tickets (
  id uuid primary key default gen_random_uuid(),
  name text not null default '',
  contact text not null,
  message text not null,
  created_at timestamptz not null default now(),
  constraint feedback_tickets_name_len check (char_length(name) <= 40),
  constraint feedback_tickets_contact_len check (char_length(contact) between 1 and 80),
  constraint feedback_tickets_message_len check (char_length(message) between 1 and 1000)
);

create index if not exists feedback_tickets_created_at_idx
  on feedback_tickets (created_at desc);
