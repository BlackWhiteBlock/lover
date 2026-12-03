-- 刷新令牌轮换后，旧令牌在短时间内仍可取回同一次换发的新令牌。
-- 切页面时多条请求会一起刷新，第二次不能把刚续上的会话判成失效。

alter table auth_sessions
  add column if not exists previous_refresh_token_hash char(64),
  add column if not exists refresh_token_replay text,
  add column if not exists refresh_rotated_at timestamptz;
