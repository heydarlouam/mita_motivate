revoke update on public.profiles from authenticated;
grant update (display_name, avatar_path, locale, timezone) on public.profiles to authenticated;
