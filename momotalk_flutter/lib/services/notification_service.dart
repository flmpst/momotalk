import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

  void Function(String?)? onNotificationTap;

  Future<void> init() async {
    if (kIsWeb) return;
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const linuxSettings = LinuxInitializationSettings(defaultActionName: 'Open');
    const windowsSettings = WindowsInitializationSettings(
      appName: 'MoMoTalk',
      appUserModelId: 'MoMoTalk.MoMoTalk',
      guid: '38b87be3-68f4-4a9d-bf38-e9cfb2b7ac97',
    );

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
        linux: linuxSettings,
        windows: windowsSettings,
      ),
      onDidReceiveNotificationResponse: (response) {
        onNotificationTap?.call(response.payload);
      },
    );
  }

  Future<bool?> requestAndroidPermission() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      return await android.requestNotificationsPermission();
    }
    return null;
  }

  Future<void> showMessageNotification({
    required String title,
    required String body,
    String? conversationId,
    String chatType = 'PRIVATE',
  }) async {
    if (kIsWeb) return;
    final id = conversationId?.hashCode ?? DateTime.now().millisecondsSinceEpoch;
    final payload = conversationId != null ? '$chatType:$conversationId' : null;
    const androidDetails = AndroidNotificationDetails(
      'messages', '消息',
      channelDescription: '新消息通知',
      importance: Importance.high,
      priority: Priority.high,
    );
    const linuxDetails = LinuxNotificationDetails(
      defaultActionName: '打开',
    );
    const windowsDetails = WindowsNotificationDetails();
    const details = NotificationDetails(
      android: androidDetails,
      linux: linuxDetails,
      windows: windowsDetails,
    );
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
  }
}
