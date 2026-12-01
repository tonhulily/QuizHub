import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/core/design_system/app_theme.dart';
import 'package:quizhub/core/network/api_exception.dart';
import 'package:quizhub/core/services/social_events.dart';
import 'package:quizhub/data/models/auth_session.dart';
import 'package:quizhub/data/repositories/friend_repository.dart';
import 'package:quizhub/data/repositories/post_repository.dart';
import 'package:quizhub/data/repositories/user_repository.dart';
import 'package:quizhub/dev/preview_backend.dart';
import 'package:quizhub/di/locator.dart';
import 'package:quizhub/features/profile/view/user_profile_view.dart';
import 'package:quizhub/features/profile/widgets/friend_actions.dart';

import '../helpers/blocking_fixture.dart';
import '../helpers/fake_profile.dart';

/// QH-QA-017: profile đảo hai cờ, stats khớp hướng theo dõi thực tế.
class _FollowApi extends UnfilteredSocialApi {
  bool following = false;
  bool followedBy = true;
  bool reverseProfile = true;
  bool incoming = true;
  bool friend = false;
  bool statsFail = false;
  bool mutationFail = false;
  Map<String, dynamic>? statsRelationship;
  Completer<void>? statsGate;

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    if (o.path == '/users/2') {
      requests.add(o);
      return UnfilteredSocialApi.jsonResponse({
        ...blockingUser(2),
        'relationships': {
          'is_friend': friend,
          'friend_request_status': friend ? 'ACCEPTED' : 'PENDING',
          'is_following': reverseProfile ? followedBy : following,
          'is_followed': reverseProfile ? following : followedBy,
        },
      });
    }
    if (o.path == '/users/2/relationship-stats') {
      requests.add(o);
      await statsGate?.future;
      return UnfilteredSocialApi.jsonResponse({
        'user_id': 2,
        'relationship_with_me':
            statsRelationship ??
            {
              'following': following,
              'followed_by': followedBy,
              'blocked': false,
            },
      }, status: statsFail ? 503 : 200);
    }
    if (o.path == '/friendships/requests/received') {
      requests.add(o);
      return UnfilteredSocialApi.jsonResponse(
        blockingPage([
          if (incoming) {'requester': blockingUser(2)},
        ]),
      );
    }
    if (o.path == '/follows/2') {
      requests.add(o);
      if (!mutationFail) following = o.method == 'POST';
      return UnfilteredSocialApi.jsonResponse(
        null,
        status: mutationFail ? 503 : 200,
      );
    }
    return super.fetch(o, body, cancel);
  }
}

Widget _host() => withRole(
  UserRole.student,
  MaterialApp(
    theme: AppTheme.lightTheme,
    home: UserProfileView(
      userId: 2,
      actionsBuilder: (_, p) => FriendActions(profile: p),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FollowApi api;
  late BlockingFixture fixture;
  setUp(() async {
    await getIt.reset();
    api = _FollowApi();
    fixture = await BlockingFixture.create(adapter: api);
    getIt.registerSingleton<UserRepository>(fixture.users);
    getIt.registerSingleton<PostRepository>(fixture.posts);
    getIt.registerSingleton<FriendRepository>(fixture.friends);
    getIt.registerSingleton<SocialEvents>(
      SocialEvents(),
      dispose: (e) => e.dispose(),
    );
  });
  tearDown(() async {
    await getIt.reset();
    await fixture.dispose();
  });

  for (final following in [false, true]) {
    for (final followedBy in [false, true]) {
      test(
        'profile dùng stats $following/$followedBy và giữ nguyên PENDING',
        () async {
          api.following = following;
          api.followedBy = followedBy;
          final p = await fixture.users.getUser(2);
          expect(p.relationships!.isFollowing, following);
          expect(p.relationships!.isFollowed, followedBy);
          expect(p.relationships!.isFriend, isFalse);
          expect(p.relationships!.friendRequestStatus, 'PENDING');
          expect(api.requests.map((r) => '${r.method} ${r.path}'), [
            'GET /users/2',
            'GET /users/2/relationship-stats',
          ]);
        },
      );
    }
  }

  for (final malformed in [
    <String, dynamic>{},
    {'following': false},
    {'following': 'false', 'followed_by': true},
  ]) {
    test(
      'thiếu/sai kiểu stats không mặc định thành không theo dõi: $malformed',
      () async {
        api.statsRelationship = malformed;
        await expectLater(
          fixture.users.getUser(2),
          throwsA(isA<ApiException>()),
        );
        expect(api.requests.every((r) => r.method == 'GET'), isTrue);
      },
    );
  }

  test('profile đã đúng chiều vẫn giữ đúng, không đảo toàn bộ field', () async {
    api.reverseProfile = false;
    final p = await fixture.users.getUser(2);
    expect(p.relationships!.isFollowing, isFalse);
    expect(p.relationships!.isFollowed, isTrue);
  });

  test('xác nhận follow không làm mất trạng thái bạn bè ACCEPTED', () async {
    api.friend = true;
    final p = await fixture.users.getUser(2);
    expect(p.relationships!.isFriend, isTrue);
    expect(p.relationships!.friendRequestStatus, 'ACCEPTED');
  });

  test('preview đọc stats mới sau follow/unfollow', () async {
    final preview = await BlockingFixture.create(adapter: PreviewBackend());
    addTearDown(preview.dispose);
    await preview.friends.follow(5);
    expect((await preview.users.getUser(5)).relationships!.isFollowing, isTrue);
    await preview.friends.unfollow(5);
    expect(
      (await preview.users.getUser(5)).relationships!.isFollowing,
      isFalse,
    );
  });

  for (final following in [false, true]) {
    testWidgets(
      'UI chiều $following bấm đúng follow/unfollow, giữ pending khi mở lại',
      (tester) async {
        addTearDown(() async => tester.pumpWidget(const SizedBox.shrink()));
        api.following = following;
        api.followedBy = !following;
        api.incoming = !following;
        await tester.pumpWidget(_host());
        await tester.pumpAndSettle();
        final label = following ? 'Đang theo dõi' : 'Theo dõi';
        expect(find.text(label), findsOneWidget);
        expect(
          find.text(api.incoming ? 'Xác nhận' : 'Đã gửi lời mời'),
          findsOneWidget,
        );
        expect(api.requests.every((r) => r.method == 'GET'), isTrue);
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(
          api.requests.any(
            (r) =>
                r.path == '/follows/2' &&
                r.method == (following ? 'DELETE' : 'POST'),
          ),
          isTrue,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(_host());
        await tester.pumpAndSettle();
        expect(
          find.text(following ? 'Theo dõi' : 'Đang theo dõi'),
          findsOneWidget,
        );
        expect(
          find.text(api.incoming ? 'Xác nhận' : 'Đã gửi lời mời'),
          findsOneWidget,
        );
        expect(
          api.requests
              .where((r) => r.method != 'GET')
              .every((r) => r.path == '/follows/2'),
          isTrue,
        );
      },
    );
  }

  testWidgets('kéo làm mới cập nhật nút theo stats mới, không đổi pending', (
    tester,
  ) async {
    addTearDown(() async => tester.pumpWidget(const SizedBox.shrink()));
    await tester.pumpWidget(_host());
    await tester.pumpAndSettle();
    expect(find.text('Theo dõi'), findsOneWidget);
    api.following = true;
    final refresh = tester
        .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
        .show();
    await tester.pumpAndSettle();
    await refresh;
    expect(find.text('Đang theo dõi'), findsOneWidget);
    expect(find.text('Xác nhận'), findsOneWidget);
    expect(
      api.requests.where((r) => r.path.endsWith('relationship-stats')),
      hasLength(2),
    );
    expect(api.requests.every((r) => r.method == 'GET'), isTrue);
  });

  testWidgets('bỏ theo dõi lỗi giữ nhãn và quan hệ cũ', (tester) async {
    addTearDown(() async => tester.pumpWidget(const SizedBox.shrink()));
    api.following = true;
    api.followedBy = false;
    api.incoming = false;
    api.mutationFail = true;
    await tester.pumpWidget(_host());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Đang theo dõi'));
    await tester.tap(find.text('Đang theo dõi'));
    await tester.pumpAndSettle();
    expect(find.text('Đang theo dõi'), findsOneWidget);
    expect(find.text('Đã gửi lời mời'), findsOneWidget);
    expect(
      api.requests.any((r) => r.method == 'DELETE' && r.path == '/follows/2'),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('stats lỗi hiện Thử lại; hồi phục mới hiện nút follow đúng', (
    tester,
  ) async {
    addTearDown(() async => tester.pumpWidget(const SizedBox.shrink()));
    api.statsFail = true;
    await tester.pumpWidget(_host());
    await tester.pumpAndSettle();
    expect(find.text('Thử lại'), findsOneWidget);
    expect(find.text('Theo dõi'), findsNothing);
    expect(find.text('Đang theo dõi'), findsNothing);
    api.statsFail = false;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Theo dõi'), findsOneWidget);
    expect(api.requests.every((r) => r.method == 'GET'), isTrue);
  });

  testWidgets('stats còn chờ không hiện trạng thái follow từ profile bị đảo', (
    tester,
  ) async {
    addTearDown(() async => tester.pumpWidget(const SizedBox.shrink()));
    final gate = Completer<void>();
    api.statsGate = gate;
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    await tester.pumpWidget(_host());
    await tester.pump();
    expect(find.text('Theo dõi'), findsNothing);
    expect(find.text('Đang theo dõi'), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Theo dõi'), findsOneWidget);
  });
}
