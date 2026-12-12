import '../../data/models/notification_models.dart';
import '../../data/repositories/notification_repository.dart';
import 'local_notifier.dart';

class NotificationWatcher {
  final NotificationRepository _repository;
  final LocalNotifier _notifier;
  final void Function()? onNew;

  NotificationWatcher(this._repository, this._notifier, {this.onNew});

  final _shown = <int, NotificationModel>{};
  int? _lastId;
  bool _syncing = false;
  bool _again = false;
  bool _stopped = false;

  NotificationModel? find(int id) => _shown[id];

  void stop() => _stopped = true;

  Future<void> sync() async {
    if (_stopped) return;
    if (_syncing) {
      _again = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _again = false;
        await _syncOnce();
      } while (_again && !_stopped);
    } finally {
      _syncing = false;
    }
  }

  Future<void> _syncOnce() async {
    try {
      final response = await _repository.getNotifications();
      if (_stopped) return;

      final items = response.page.items;
      final last = _lastId;
      var newest = last ?? 0;
      for (final item in items) {
        if (item.notificationId > newest) newest = item.notificationId;
      }
      _lastId = newest;
      if (last == null) return;

      final fresh =
          items
              .where((n) => n.notificationId > last && n.readAt == null)
              .toList()
            ..sort((a, b) => a.notificationId.compareTo(b.notificationId));
      if (fresh.isEmpty) return;

      onNew?.call();
      for (final item in fresh) {
        _shown[item.notificationId] = item;
        await _notifier.show(
          id: item.notificationId,
          title: item.title,
          body: item.body,
        );
      }
    } catch (_) {
      // Mất mạng: lần báo hoặc lần kết nối lại sau sẽ tải bù.
    }
  }
}
