alter table outing_places
  add column if not exists address varchar(160) not null default '';
