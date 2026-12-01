-- Cross-column active-link uniqueness and concurrency-safe pending bind expiry.

create or replace function enforce_one_active_couple_link() returns trigger language plpgsql as $$
declare
  user_id uuid;
begin
  for user_id in
    select id
    from (values (new.user_a_id), (new.user_b_id)) as users(id)
    order by id
  loop
    perform pg_advisory_xact_lock(hashtextextended(user_id::text, 0));
  end loop;

  if new.status <> 'active' then return new; end if;
  if exists (
    select 1
    from couple_links
    where status = 'active'
      and id <> new.id
      and (
        user_a_id in (new.user_a_id, new.user_b_id)
        or user_b_id in (new.user_a_id, new.user_b_id)
      )
  ) then
    raise exception 'user already has an active couple link'
      using errcode = '23505', constraint = 'couple_links_one_active_per_user';
  end if;
  return new;
end $$;

create trigger couple_links_one_active_per_user
  before insert or update of status, user_a_id, user_b_id on couple_links
  for each row execute function enforce_one_active_couple_link();

create or replace function prepare_pending_bind_request() returns trigger language plpgsql as $$
declare
  user_id uuid;
begin
  if new.status <> 'pending' then return new; end if;
  for user_id in
    select id
    from (values (new.requester_id), (new.target_user_id)) as users(id)
    order by id
  loop
    perform pg_advisory_xact_lock(hashtextextended(user_id::text, 1));
  end loop;

  update couple_bind_requests
  set status = 'expired', resolved_at = coalesce(resolved_at, now())
  where status = 'pending'
    and expires_at <= now()
    and (
      requester_id in (new.requester_id, new.target_user_id)
      or target_user_id in (new.requester_id, new.target_user_id)
    );
  return new;
end $$;

create trigger couple_bind_requests_prepare_pending
  before insert on couple_bind_requests
  for each row execute function prepare_pending_bind_request();
