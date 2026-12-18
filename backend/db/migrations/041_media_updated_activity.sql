-- 对方改动已发布时光时，可以再次提醒（与「新时光」同一条收件箱，读过后也能重新打开）。

alter table partner_activity_events
  drop constraint if exists partner_activity_events_type_check;

alter table partner_activity_events
  add constraint partner_activity_events_type_check
  check (type in (
    'letter_instant',
    'letter_capsule',
    'media_created',
    'media_updated',
    'anniversary_created',
    'outing_invited',
    'outing_accepted',
    'outing_declined',
    'outing_cancelled'
  ));
