
abstract class AppStorage {
  Future<void> setString(String key, String value);
  String? getString(String key);

  Future<void> setInt(String key, int value);
  int? getInt(String key);

  Future<void> setBool(String key, bool value);
  bool? getBool(String key);

  // ✅ NEW
  Future<void> setDouble(String key, double value);
  double? getDouble(String key);

  Future<void> remove(String key);
  Future<void> reload();

  Future<void> setStringList(String key, List<String> values);
  List<String> getStringList(String key);
}


class StorageKeys {
  // Favorites
  static const favoritesItemIds = "favorites_item_ids_v1";

  // Local-first engagement journal
  static const engagementGuestId = "engagement_guest_id_v1";
  static const engagementEvents = "engagement_events_v1";

  // Settings
  static const themeMode = "settings_theme_mode_v1"; // system/light/dark
  static const textScale = "settings_text_scale_v1"; // double
  static const fontFamily = "settings_font_family_v1"; // string
  static const motionSlowdown = "settings_motion_slowdown_v1"; // double
  static const colorPalette = "settings_color_palette_v1";
  static const customPaletteColor = "settings_custom_palette_color_v1";
  static const customPaletteTarget = "settings_custom_palette_target_v1";
  static const sectionColors = "settings_section_colors_v1";
  static const settingsSyncPending = "settings_sync_pending_v1";
  static const notificationsSyncPending = "notifications_sync_pending_v1";
  static const dailyGoal = "activity_daily_goal_v1";
  static const dailyGoalSyncPending = "activity_daily_goal_sync_pending_v1";
  static const playbackCache = "activity_playback_cache_v1";
  static const playbackSyncPending = "activity_playback_sync_pending_v1";
  static const playbackPendingItems = "activity_playback_pending_items_v1";

}