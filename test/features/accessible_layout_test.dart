import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/core/design_system/app_theme.dart';
import 'package:quizhub/core/services/chat_realtime.dart';
import 'package:quizhub/core/services/social_events.dart';
import 'package:quizhub/core/widgets/state_views.dart';
import 'package:quizhub/data/models/auth_session.dart';
import 'package:quizhub/data/models/author_model.dart';
import 'package:quizhub/data/models/chat_models.dart';
import 'package:quizhub/data/models/cursor_page.dart';
import 'package:quizhub/data/models/post_model.dart';
import 'package:quizhub/data/repositories/chat_repository.dart';
import 'package:quizhub/di/locator.dart';
import 'package:quizhub/features/chat/view/conversations_view.dart';
import 'package:quizhub/shared/post/post_card.dart';

import '../helpers/chat_fixture.dart';
import '../helpers/fake_profile.dart';

// Ca hồi quy dựa trên hai test overflow của QA tại ece016a7.
// Các ca bị BLOCKED do harness nằm ngoài phạm vi kiểm tra này.
const _longName =
    'Trần Thị Lan với tên hiển thị rất dài cho màn hình nhỏ và cỡ chữ lớn';
final _longText = List.filled(
  48,
  'Nội dung dài có thể xuống dòng đầy đủ',
).join(' ');

Widget _app(Widget home, {UserRole role = UserRole.student}) => withRole(
  role,
  MaterialApp(
    theme: AppTheme.lightTheme,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(2)),
      child: child!,
    ),
    home: home,
  ),
);

void _narrow(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

class _ConversationRows implements ChatRepository {
  @override
  Future<CursorPage<ChatConversation>> conversations({String? after}) async =>
      CursorPage(
        items: [
          ChatConversation(
            conversationId: 1,
            title: _longName,
            lastMessage: ChatMessage(
              messageId: 1,
              conversationId: 1,
              senderId: 2,
              content: _longText,
            ),
          ),
        ],
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<ChatFixture> _setupChat(
  WidgetTester tester, {
  ChatRepository? repository,
}) async {
  await getIt.reset();
  final fixture = ChatFixture();
  getIt.registerSingleton<ChatRepository>(repository ?? fixture.repo);
  getIt.registerSingleton<ChatRealtime>(fixture.data.realtime);
  getIt.registerSingleton<SocialEvents>(
    SocialEvents(),
    dispose: (events) => events.dispose(),
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await getIt.reset();
    await fixture.dispose();
  });
  return fixture;
}

void main() {
  testWidgets('conversation list: search/filter remain usable with long rows', (
    tester,
  ) async {
    _narrow(tester);
    await _setupChat(tester, repository: _ConversationRows());
    await tester.pumpWidget(_app(const ConversationsView()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('conversation_search')), findsOneWidget);
    expect(find.text('Chưa đọc').hitTestable(), findsOneWidget);
    expect(find.text('Tất cả').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Chưa đọc'));
    await tester.pumpAndSettle();
    expect(find.text(_longName), findsNothing);
    expect(find.text('Bạn đã đọc hết tin nhắn'), findsOneWidget);
    await tester.tap(find.text('Tất cả'));
    await tester.pumpAndSettle();
    expect(find.text(_longName), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('conversation_search')));
    await tester.enterText(
      find.byKey(const ValueKey('conversation_search')),
      'không có kết quả',
    );
    await tester.pumpAndSettle();
    expect(find.text('Không tìm thấy cuộc trò chuyện'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('feed: long author/post text does not cover available actions', (
    tester,
  ) async {
    _narrow(tester);
    await getIt.reset();
    addTearDown(getIt.reset);
    var shares = 0;
    final post = PostModel(
      postId: 71,
      content: _longText,
      author: const AuthorModel(userId: 2, fullName: _longName),
      reactCount: 3,
      commentCount: 2,
      createdAt: DateTime.now(),
    );
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: SingleChildScrollView(
            child: PostCard(post: post, onShare: (_) => shares++),
          ),
        ),
      ),
    );
    expect(find.text(_longName), findsOneWidget);
    expect(find.text('Xem thêm'), findsOneWidget);
    await tester.tap(find.text('Xem thêm'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Bình luận'));
    expect(find.text('Bình luận'), findsOneWidget);
    await tester.ensureVisible(find.text('Chia sẻ'));
    expect(find.text('Chia sẻ').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Chia sẻ'));
    await tester.pump();
    expect(shares, 1);
    expect(tester.takeException(), isNull);
  });

  for (final error in [false, true]) {
    testWidgets(
      'trạng thái ${error ? 'lỗi' : 'rỗng'} cuộn được trong khung thấp ở chữ 200%',
      (tester) async {
        _narrow(tester);
        var tapped = false;
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  height: 180,
                  child: error
                      ? ErrorView(
                          message: _longText,
                          onRetry: () => tapped = true,
                        )
                      : EmptyView(
                          title: 'Không tìm thấy cuộc trò chuyện',
                          message: _longText,
                          action: TextButton(
                            onPressed: () => tapped = true,
                            child: const Text('Thử lại'),
                          ),
                        ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Thử lại'));
        await tester.pumpAndSettle();
        expect(find.text('Thử lại').hitTestable(), findsOneWidget);
        await tester.tap(find.text('Thử lại'));
        await tester.pump();
        expect(tapped, isTrue);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
