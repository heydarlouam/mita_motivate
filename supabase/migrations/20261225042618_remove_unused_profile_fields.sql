-- Remove profile fields that are not used by the client.
-- avatar_path is never populated and the app has no avatar feature.
-- timezone is never populated and the app does not capture a device timezone.
alter table public.profiles
  drop column if exists avatar_path,
  drop column if exists timezone;
