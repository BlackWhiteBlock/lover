-- 创建时在同一事务内占用任务键并关联媒体。删除媒体后保留键，避免迟到的重试重新发布。
create table media_create_keys (
  uploader_id uuid not null references users(id) on delete cascade,
  idempotency_key varchar(80) not null check (idempotency_key ~ '^[a-zA-Z0-9_-]{1,80}$'),
  media_item_id uuid unique references media_items(id) on delete set null,
  primary key (uploader_id, idempotency_key)
);
