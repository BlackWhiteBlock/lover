-- 地点备注：门票、闭园、预约这类注意事项。空字符串表示没有备注。

alter table outing_places
  add column if not exists note text not null default '';
