-- 景点坐标用于按距离抽选。用户自己的位置不入库。
-- record_memory：对方同意后是否自动建一条待完成时光。

alter table outing_places
  add column if not exists latitude double precision,
  add column if not exists longitude double precision;

alter table outing_invites
  add column if not exists record_memory boolean not null default true;
