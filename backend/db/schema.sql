-- Lover PostgreSQL schema. The executable, versioned definition is:
-- db/migrations/*.sql
--
-- Fresh database:
--   npm run db:migrate
--
-- This schema manifest intentionally points at the migration as the single
-- source of truth so schema and migration cannot silently diverge.
\ir migrations/001_initial.sql
\ir migrations/002_qiniu_storage.sql
\ir migrations/003_media_item_assets.sql
\ir migrations/004_personal_lover_spaces.sql
\ir migrations/005_user_avatar_asset.sql
\ir migrations/006_bind_request_ttl_and_one_incoming.sql
\ir migrations/007_user_couple_cover.sql
\ir migrations/008_letters_unlock_on_bind_check.sql
\ir migrations/009_daily_quotes.sql
\ir migrations/010_solo_daily_quotes.sql
\ir migrations/011_partner_activity.sql
\ir migrations/012_media_unread.sql
\ir migrations/013_letter_reads.sql
\ir migrations/014_outings.sql
\ir migrations/015_admin.sql
\ir migrations/016_outing_place_image.sql
\ir migrations/017_outing_place_address.sql
\ir migrations/018_outing_place_catalog.sql
\ir migrations/019_outing_place_categories.sql
\ir migrations/020_outing_cities.sql
\ir migrations/021_outing_place_coordinates.sql
\ir migrations/022_outing_invite_meet_at.sql
\ir migrations/023_remove_legacy_couple_invites.sql
\ir migrations/024_relationship_concurrency_guards.sql
\ir migrations/025_push_devices.sql
\ir migrations/026_outing_place_favorites.sql
\ir migrations/027_outing_place_note.sql
\ir migrations/028_outing_activity.sql
\ir migrations/029_app_releases.sql
\ir migrations/030_legal_links.sql
\ir migrations/031_feedback_tickets.sql
\ir migrations/032_feedback_source.sql
\ir migrations/033_feedback_status.sql
\ir migrations/034_refresh_token_grace.sql
\ir migrations/035_review_login_and_sms_guard.sql
\ir migrations/036_push_ios.sql
\ir migrations/037_outing_accepted_at.sql
\ir migrations/038_outing_limits_and_completed.sql
\ir migrations/039_qiniu_censor_records.sql
\ir migrations/040_push_vendors.sql
\ir migrations/041_media_updated_activity.sql
\ir migrations/042_media_create_idempotency.sql
