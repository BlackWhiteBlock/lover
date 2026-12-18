-- 极光 RegistrationID 不能拿去调厂商接口，旧登记全部作废。用户下次打开 App 会重新上报。
delete from push_devices;

alter table push_devices
  alter column registration_id type varchar(1024);

alter table push_devices
  add column vendor varchar(16) not null default 'huawei';

alter table push_devices
  alter column vendor drop default;

alter table push_devices
  add constraint push_devices_vendor_check
  check (vendor in ('apns', 'huawei', 'honor', 'xiaomi', 'oppo', 'vivo', 'harmony'));

alter table push_devices
  add column sandbox boolean not null default false;
