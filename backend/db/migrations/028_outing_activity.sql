-- 约会邀请的应用内提示：邀请、答应、下次再说、取消各记一条。

alter table partner_activity_events
  drop constraint if exists partner_activity_events_type_check;

alter table partner_activity_events
  add constraint partner_activity_events_type_check
  check (type in (
    'letter_instant',
    'letter_capsule',
    'media_created',
    'anniversary_created',
    'outing_invited',
    'outing_accepted',
    'outing_declined',
    'outing_cancelled'
  ));

alter table partner_activity_events
  drop constraint if exists partner_activity_events_entity_type_check;

alter table partner_activity_events
  add constraint partner_activity_events_entity_type_check
  check (entity_type in ('letter', 'media', 'anniversary', 'outing'));
