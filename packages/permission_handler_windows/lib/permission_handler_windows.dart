import 'package:permission_handler_platform_interface/permission_handler_platform_interface.dart';

/// أذونات ويندوز بدون كود أصلي: ويندوز يتحكم بالمايك والكامرة من إعدادات
/// الخصوصية بالنظام، والتطبيق ما يطلب منه شي — نفس اللي جانت ترجعه
/// النسخة الأصلية (مسموح).
class PermissionHandlerWindows extends PermissionHandlerPlatform {
  PermissionHandlerWindows() : super();

  static void registerWith() {
    PermissionHandlerPlatform.instance = PermissionHandlerWindows();
  }

  @override
  Future<PermissionStatus> checkPermissionStatus(Permission permission) async =>
      PermissionStatus.granted;

  @override
  Future<ServiceStatus> checkServiceStatus(Permission permission) async =>
      ServiceStatus.enabled;

  @override
  Future<bool> openAppSettings() async => false;

  @override
  Future<Map<Permission, PermissionStatus>> requestPermissions(
    List<Permission> permissions,
  ) async =>
      {for (final permission in permissions) permission: PermissionStatus.granted};

  @override
  Future<bool> shouldShowRequestPermissionRationale(Permission permission) async =>
      false;
}
