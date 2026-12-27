import '../core/reminder.dart';

/// M4 提醒/后台常驻相关的平台能力。
///
/// 单独成一个接口（而不是往 [PlatformServices] 里加方法），
/// 这样 M2/M3 已有的测试假实现不需要跟着改，也不会影响已交付的发现逻辑。
abstract class ReminderPlatform {
  /// 这个平台能不能弹系统通知（Windows 托盘气泡 / Android 通知栏）。
  bool get supportsNotifications;

  /// true = 由 Dart 在应用内计时并主动弹通知（Windows 托盘常驻）；
  /// false = 由原生系统闹钟/广播负责到点提醒（Android）。
  bool get usesInAppReminderTimer;

  /// 是否支持「开机自启」（Windows：注册表 Run + --tray；Android 无此项）。
  bool get supportsAutoStart;

  /// 是否支持在应用内向系统申请通知权限（Android 13+ 的 POST_NOTIFICATIONS 弹窗）。
  bool get supportsNotificationPermission;

  /// 当前是否已获得系统通知权限。
  Future<bool> notificationPermissionGranted();

  /// 请求系统通知权限；返回请求后是否已获得。
  Future<bool> requestNotificationPermission();

  /// 跳到系统里的本应用通知设置页。
  Future<void> openNotificationSettings();

  /// 发一条系统通知（Windows：托盘气泡）。返回系统是否已接受。
  Future<bool> showNotification({required String title, required String body});

  /// 把最新排程/文案交给原生（Android：AlarmManager 重排；Windows：无操作返回）。
  Future<void> syncReminderSchedule(ReminderSchedule schedule);

  /// Windows：关闭窗口时是否隐藏到托盘继续运行。Android：无操作返回 false。
  Future<bool> setCloseToTray(bool enabled);

  /// Windows：设置开机自启（--tray）。Android：无操作返回 false。
  Future<bool> setAutoStart(bool enabled);
}
