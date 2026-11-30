-- 去哪玩地点背景图。未上传时客户端继续使用内置图。

alter table outing_places
  add column if not exists image_key text,
  add column if not exists image_mime varchar(80);
