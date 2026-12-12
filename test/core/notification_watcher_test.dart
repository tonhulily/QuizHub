import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/core/notifications/local_notifier.dart';
import 'package:quizhub/core/notifications/notification_watcher.dart';
import 'package:quizhub/data/models/cursor_page.dart';
import 'package:quizhub/data/models/notification_models.dart';
import 'package:quizhub/data/repositories/notification_repository.dart';

class _Repo implements NotificationRepository {
  List<NotificationModel> items = [];
  bool fail = false;

  @override
  Future<NotificationPageResponse> getNotifications({
    String? after,
    int limit = 20,
  }) async {
    if (fail) throw Exception('offline');
    return NotificationPageResponse(
      page: CursorPage(items: List.of(items)),
      unreadCount: 0,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Notifier implements LocalNotifier {
  final shown = <int>[];

  @override
  set onTap(void Function(int id)? handler) {}

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async => shown.add(id);

  @override
  Future<void> cancelAll() async {}
}

NotificationModel _n(int id, {bool read = false}) =>
    NotificationModel.fromJson({
      'notification_id': id,
      'title': 't$id',
      if (read) 'read_at': '2026-12-12T00:00:00Z',
    });

void main() {
  late _Repo repo;
  late _Notifier notifier;
  late NotificationWatcher watcher;
  var changes = 0;

  setUp(() {
    repo = _Repo()..items = [_n(1)];
    notifier = _Notifier();
    changes = 0;
    watcher = NotificationWatcher(repo, notifier, onNew: () => changes++);
  });

  test('lần đầu chỉ ghi mốc', () async {
    await watcher.sync();
    expect(notifier.shown, isEmpty);
  });

  test('chỉ hiện mục mới chưa đọc, mỗi mục một lần', () async {
    await watcher.sync();
    repo.items = [_n(3), _n(2, read: true), _n(1)];
    await watcher.sync();
    await watcher.sync();
    expect(notifier.shown, [3]);
    expect(changes, 1);
    expect(watcher.find(3)?.title, 't3');
  });

  test('lỗi mạng không làm mất mốc', () async {
    await watcher.sync();
    repo.fail = true;
    await watcher.sync();
    repo
      ..fail = false
      ..items = [_n(2), _n(1)];
    await watcher.sync();
    expect(notifier.shown, [2]);
  });

  test('sự kiện đến giữa lúc đang tải vẫn được xử lý', () async {
    await watcher.sync();
    final first = watcher.sync();
    repo.items = [_n(2), _n(1)];
    await watcher.sync();
    await first;
    expect(notifier.shown, [2]);
  });

  test('đã dừng thì không hiện gì', () async {
    await watcher.sync();
    watcher.stop();
    repo.items = [_n(2)];
    await watcher.sync();
    expect(notifier.shown, isEmpty);
  });
}
