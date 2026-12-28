import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/core/network/api_exception.dart';
import 'package:quizhub/data/models/badge_models.dart';
import 'package:quizhub/data/repositories/badge_repository.dart';
import 'package:quizhub/di/locator.dart';
import 'package:quizhub/features/badge/view/badges_view.dart';

class _FakeBadges implements BadgeRepository {
  List<BadgeItem> mineList = const [];
  List<BadgeItem> catalogList = const [];
  List<BadgeItem> userList = const [];
  int? askedUser;
  Object? failure;

  @override
  Future<List<BadgeItem>> mine() async {
    if (failure != null) throw failure!;
    return mineList;
  }

  @override
  Future<List<BadgeItem>> catalog() async => catalogList;

  @override
  Future<List<BadgeItem>> ofUser(int userId) async {
    askedUser = userId;
    return userList;
  }
}

void main() {
  late _FakeBadges repo;

  setUp(() {
    repo = _FakeBadges();
    if (getIt.isRegistered<BadgeRepository>()) {
      getIt.unregister<BadgeRepository>();
    }
    getIt.registerSingleton<BadgeRepository>(repo);
  });

  tearDown(() => getIt.reset());

  Widget app(Widget child) => MaterialApp(home: child);

  test('BadgeItem.fromJson: cấp bậc, ngày đạt và URL ảnh', () {
    final b = BadgeItem.fromJson({
      'badge_id': 2,
      'name': 'Cây bút Vàng',
      'description': 'Được duyệt 50 câu',
      'badge_tier': 'GOLD',
      'icon_url': '/badges/x.png',
      'earned_at': '2026-10-05T12:00:00Z',
      'active': true,
    });
    expect(b.tier, BadgeTier.gold);
    expect(b.earnedAt, isNotNull);
    expect(b.imageUrl, isNull);
    final abs = BadgeItem.fromJson({
      'badge_id': 3,
      'name': 'x',
      'icon_url': 'https://cdn.example.com/b.png',
    });
    expect(abs.imageUrl, 'https://cdn.example.com/b.png');
    expect(abs.tier, BadgeTier.bronze);
  });

  testWidgets('của tôi: hiện huy hiệu đã đạt và chưa đạt', (tester) async {
    repo
      ..mineList = [
        BadgeItem(
          badgeId: 1,
          name: 'Tập sự Biên soạn',
          description: 'Được duyệt 10 câu',
          earnedAt: DateTime(2026, 10, 5),
        ),
      ]
      ..catalogList = const [
        BadgeItem(badgeId: 1, name: 'Tập sự Biên soạn'),
        BadgeItem(
          badgeId: 2,
          name: 'Cây bút Vàng',
          description: 'Được duyệt 50 câu',
          tier: BadgeTier.silver,
        ),
        BadgeItem(badgeId: 9, name: 'Huy hiệu đã khóa', active: false),
      ];
    await tester.pumpWidget(app(const BadgesView()));
    await tester.pumpAndSettle();

    expect(find.text('Đã đạt (1)'), findsOneWidget);
    expect(find.text('Tập sự Biên soạn'), findsOneWidget);
    expect(find.text('Đạt ngày 05/10/2026'), findsOneWidget);
    expect(find.text('Chưa đạt (1)'), findsOneWidget);
    expect(find.text('Cây bút Vàng'), findsOneWidget);
    expect(find.text('Huy hiệu đã khóa'), findsNothing);
  });

  testWidgets('của tôi: chưa có huy hiệu thì báo trống', (tester) async {
    await tester.pumpWidget(app(const BadgesView()));
    await tester.pumpAndSettle();

    expect(find.text('Bạn chưa có huy hiệu nào'), findsOneWidget);
    expect(find.textContaining('Chưa đạt'), findsNothing);
  });

  testWidgets('người khác: chỉ gọi huy hiệu của người đó', (tester) async {
    repo.userList = const [BadgeItem(badgeId: 4, name: 'Chiến binh')];
    await tester.pumpWidget(app(const BadgesView(userId: 42)));
    await tester.pumpAndSettle();

    expect(repo.askedUser, 42);
    expect(find.text('Chiến binh'), findsOneWidget);
    expect(find.textContaining('Chưa đạt'), findsNothing);
  });

  testWidgets('lỗi tải: hiện nút thử lại', (tester) async {
    repo.failure = const ApiException(
      type: ApiErrorType.noConnection,
      message: 'Mất kết nối',
    );
    await tester.pumpWidget(app(const BadgesView()));
    await tester.pumpAndSettle();

    expect(find.text('Mất kết nối'), findsWidgets);
  });
}
