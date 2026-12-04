do $$
declare
  constraint_name text;
begin
  select con.conname into constraint_name
  from pg_constraint con
  join pg_class rel on rel.oid = con.conrelid
  where rel.relname = 'push_devices'
    and con.contype = 'c'
    and pg_get_constraintdef(con.oid) ilike '%platform%';
  if constraint_name is not null then
    execute format('alter table push_devices drop constraint %I', constraint_name);
  end if;
end $$;

alter table push_devices
  add constraint push_devices_platform_check
  check (platform in ('android', 'harmony', 'ios'));
