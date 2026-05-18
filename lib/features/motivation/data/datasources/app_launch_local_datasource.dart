import "../../../../core/storage/app_storage.dart";

// class AppLaunchLocalDataSource {
//   final AppStorage storage;
//   AppLaunchLocalDataSource(this.storage);
//
//   static const _kOnboardingSeen = "onboarding_seen";
//
//   bool loadOnboardingSeen() => storage.getBool(_kOnboardingSeen) ?? false;
//
//   Future<void> saveOnboardingSeen(bool v) => storage.setBool(_kOnboardingSeen, v);
// }


class AppLaunchLocalDataSource {
  final AppStorage storage;
  AppLaunchLocalDataSource(this.storage);

  static const _kOnboardingSeen = "onboarding_seen";

  bool loadOnboardingSeen() => storage.getBool(_kOnboardingSeen) ?? false;

  Future<void> saveOnboardingSeen(bool v) =>
      storage.setBool(_kOnboardingSeen, v);
}