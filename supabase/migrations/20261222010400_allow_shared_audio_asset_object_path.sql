-- A single uploaded audio object may be reused by multiple content items.
-- Each content item still has its own audio_assets row for entitlement checks.
ALTER TABLE public.audio_assets
  DROP CONSTRAINT IF EXISTS audio_assets_object_path_key;
