import 'package:flutter_local_notifications/flutter_local_notifications.dart';

abstract interface class LocalNotifier {
  set onTap(void Function(int id)? handler);

  Future<void> show({
    required int id,
    required String title,
    required String body,
  });

  Future<void> cancelAll();
}

class FlutterLocalNotifier implements LocalNotifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  @override
  void Function(int id)? onTap;

  // Khởi tạo lỗi thì bỏ kết quả đã nhớ để lần sau thử lại.
  Future<void> _init() async {
    try {
      await (_ready ??= _setUp());
    } catch (_) {
      _ready = null;
      rethrow;
    }
  }

  Future<void> _setUp() async {
    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: (response) {
        final id = response.id;
        if (id != null) onTap?.call(id);
      },
    );
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
    } catch (_) {
      // Firebase đang hỏi quyền cùng lúc: dùng kết quả của lần hỏi đó.
    }
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async {
    await _init();
    await _plugin.show(
      id,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'quizhub_activity',
          'Hoạt động QuizHub',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }

  @override
  Future<void> cancelAll() async {
    // Không khởi tạo ở đây để đăng xuất không làm bật hộp xin quyền.
    try {
      await _plugin.cancelAll();
    } catch (_) {
      // Không xoá được thì thôi, không ảnh hưởng đăng xuất.
    }
  }
}
