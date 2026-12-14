import 'package:flutter/material.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/core/design_system/app_theme.dart';
import 'package:quizhub/core/network/api_exception.dart';
import 'package:quizhub/data/models/cursor_page.dart';
import 'package:quizhub/data/models/game_models.dart';
import 'package:quizhub/data/models/question_models.dart';
import 'package:quizhub/data/repositories/game_repository.dart';
import 'package:quizhub/di/locator.dart';
import 'package:quizhub/features/minigame/view/game6_view.dart';
import 'package:quizhub/features/minigame/widgets/check_in_card.dart';
import 'package:quizhub/features/minigame/widgets/game6_card.dart';

final _end = DateTime.utc(2026, 12, 12, 10);

Game6Session _session() => Game6Session(
  sessionId: 6001,
  weekNumber: 50,
  year: 2026,
  startTime: DateTime.utc(2026, 12, 12, 1),
  endTime: _end,
  questions: [
    for (final id in [1, 2, 3])
      Game6Question(
        questionId: id,
        content: 'Nội dung câu $id',
        options: const [
          QuestionOption(key: 'A', text: 'Đáp án A'),
          QuestionOption(key: 'B', text: 'Đáp án B'),
        ],
      ),
  ],
);

class _Fake implements GameRepository {
  Game6Session? session;
  GamePrediction? history;
  ApiException? submitError;
  final submits = <List<int>>[];

  CheckInStatus status = const CheckInStatus(
    currentStreak: 2,
    checkedInToday: false,
  );
  ApiException? checkInError;
  bool statusFails = false;
  int checkIns = 0;

  @override
  Future<Game6Session?> game6ActiveSession() async => session;

  @override
  Future<CursorPage<GamePrediction>> myPredictions({
    String? after,
    int limit = 20,
  }) async => CursorPage(items: [?history]);

  @override
  Future<GamePrediction> submitGame6({
    required int sessionId,
    required List<int> llmQuestionIds,
  }) async {
    final e = submitError;
    if (e != null) throw e;
    submits.add(llmQuestionIds);
    return GamePrediction(
      predictionId: 1,
      gameType: GameType.llmIdentification,
      targetId: sessionId,
      predictionData: const {},
      createdAt: DateTime.utc(2026, 12, 12, 2),
    );
  }

  @override
  Future<CheckInStatus> checkInStatus() async {
    if (statusFails) {
      throw const ApiException(
        type: ApiErrorType.noConnection,
        message: 'mất mạng',
      );
    }
    return status;
  }

  @override
  Future<CheckInResult> checkIn() async {
    final e = checkInError;
    if (e != null) throw e;
    checkIns++;
    status = const CheckInStatus(currentStreak: 3, checkedInToday: true);
    return const CheckInResult(
      coinEarned: 1,
      coinBalance: 12,
      currentStreak: 3,
      message: 'ok',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(Widget home) => MaterialApp(
  theme: AppTheme.lightTheme,
  builder: EasyLoading.init(),
  home: Scaffold(body: home),
);

Widget _game6({DateTime? now}) => _app(
  Game6View(
    liveCountdown: false,
    clock: () => now ?? DateTime.utc(2026, 12, 12, 5),
  ),
);

/// Màn cao để cả 3 câu đều được dựng (ListView dựng lười).
Future<void> _pumpGame6(WidgetTester t, [DateTime? now]) async {
  t.view
    ..physicalSize = const Size(400, 3000)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(_game6(now: now));
}

void main() {
  late _Fake games;

  setUp(() async {
    await getIt.reset();
    games = _Fake();
    getIt.registerSingleton<GameRepository>(games);
  });
  tearDown(getIt.reset);

  group('Game6Session', () {
    test('isClosed theo endTime', () {
      final s = _session();
      expect(s.isClosed(_end.subtract(const Duration(seconds: 1))), isFalse);
      expect(s.isClosed(_end), isTrue);
      expect(const Game6Session(sessionId: 1).isClosed(_end), isFalse);
    });
  });

  testWidgets('Thẻ Game 6 đổi sang "Đã nộp" sau khi nộp', (t) async {
    // Thẻ so giờ kết thúc với giờ thật
    games.session = Game6Session(
      sessionId: 6001,
      weekNumber: 50,
      endTime: DateTime.now().add(const Duration(hours: 1)),
    );
    await t.pumpWidget(_app(const SingleChildScrollView(child: Game6Card())));
    await t.pumpAndSettle();
    expect(find.text('Chơi'), findsOneWidget);

    games.history = GamePrediction(
      predictionId: 9,
      gameType: GameType.llmIdentification,
      targetId: 6001,
      createdAt: DateTime.utc(2026, 12, 12, 2),
    );
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(_app(const SingleChildScrollView(child: Game6Card())));
    await t.pumpAndSettle();
    expect(find.text('Chơi'), findsNothing);
    expect(find.text('Xem bài'), findsOneWidget);
    expect(find.text('Đã nộp'), findsOneWidget);
  });

  group('Game6View', () {
    testWidgets('chưa có phiên thì hiện trạng thái trống', (t) async {
      await _pumpGame6(t);
      await t.pumpAndSettle();
      expect(find.text('Chưa có phiên Minigame 6'), findsOneWidget);
    });

    testWidgets('chọn câu, xác nhận rồi nộp đúng danh sách', (t) async {
      games.session = _session();
      await _pumpGame6(t);
      await t.pumpAndSettle();

      expect(find.text('Đã chọn 0/3'), findsOneWidget);
      await t.tap(find.byKey(const Key('game6_switch_3')));
      await t.tap(find.byKey(const Key('game6_switch_1')));
      await t.pump();
      expect(find.text('Đã chọn 2/3'), findsOneWidget);

      await t.tap(find.text('Nộp bài'));
      await t.pumpAndSettle();
      expect(find.text('Nộp bài?'), findsOneWidget);
      await t.tap(find.text('Nộp bài').last);
      await t.pumpAndSettle();

      expect(games.submits, [
        [1, 3],
      ]);
      expect(find.textContaining('Đã nộp, chờ tổng kết'), findsOneWidget);
    });

    testWidgets('nộp lỗi thì giữ nguyên lựa chọn', (t) async {
      games.session = _session();
      games.submitError = const ApiException(
        type: ApiErrorType.business,
        statusCode: 400,
        message: 'Phiên đã kết thúc',
      );
      await _pumpGame6(t);
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('game6_switch_2')));
      await t.pump();
      await t.tap(find.text('Nộp bài'));
      await t.pumpAndSettle();
      await t.tap(find.text('Nộp bài').last);
      await t.pumpAndSettle();

      expect(games.submits, isEmpty);
      expect(find.text('Đã chọn 1/3'), findsOneWidget);
    });

    testWidgets('đã nộp trước đó thì khóa', (t) async {
      games.session = _session();
      games.history = GamePrediction(
        predictionId: 9,
        gameType: GameType.llmIdentification,
        targetId: 6001,
        // Backend thật trả khoá camelCase
        predictionData: const {
          'selectedLlmQuestionIds': [1, 3],
        },
        createdAt: DateTime.utc(2026, 12, 12, 2),
      );
      await _pumpGame6(t);
      await t.pumpAndSettle();
      expect(find.textContaining('Đã nộp, chờ tổng kết'), findsOneWidget);
      bool on(int id) =>
          t.widget<SwitchListTile>(find.byKey(Key('game6_switch_$id'))).value;
      expect([on(1), on(2), on(3)], [true, false, true]);
    });

    testWidgets('quá giờ thì khóa, không cho nộp', (t) async {
      games.session = _session();
      await _pumpGame6(t, _end.add(const Duration(minutes: 1)));
      await t.pumpAndSettle();
      expect(find.textContaining('Phiên đã kết thúc'), findsOneWidget);
      expect(find.text('Đã hết giờ'), findsOneWidget);
    });
  });

  group('CheckInCard', () {
    testWidgets('điểm danh thành công', (t) async {
      await t.pumpWidget(_app(const CheckInCard()));
      await t.pumpAndSettle();
      expect(find.textContaining('2 ngày'), findsOneWidget);

      await t.tap(find.text('Điểm danh +1 xu'));
      await t.pumpAndSettle();
      expect(games.checkIns, 1);
      expect(find.text('Đã điểm danh'), findsOneWidget);
      expect(find.textContaining('Điểm danh thành công'), findsOneWidget);
    });

    testWidgets('đã điểm danh trước đó thì nút bị khóa', (t) async {
      games.status = const CheckInStatus(
        currentStreak: 5,
        checkedInToday: true,
      );
      await t.pumpWidget(_app(const CheckInCard()));
      await t.pumpAndSettle();
      await t.tap(find.text('Đã điểm danh'), warnIfMissed: false);
      await t.pump();
      expect(games.checkIns, 0);
    });

    testWidgets('400 vì điểm danh ở máy khác thì báo đã điểm danh', (t) async {
      await t.pumpWidget(_app(const CheckInCard()));
      await t.pumpAndSettle();
      games
        ..checkInError = const ApiException(
          type: ApiErrorType.business,
          statusCode: 400,
          message: 'Bạn đã điểm danh hôm nay rồi!',
        )
        ..status = const CheckInStatus(currentStreak: 3, checkedInToday: true);
      await t.tap(find.text('Điểm danh +1 xu'));
      await t.pumpAndSettle();
      expect(find.text('Hôm nay bạn đã điểm danh rồi.'), findsOneWidget);
      expect(find.text('Đã điểm danh'), findsOneWidget);
    });

    testWidgets('tải trạng thái lỗi thì có nút Thử lại', (t) async {
      games.statusFails = true;
      await t.pumpWidget(_app(const CheckInCard()));
      await t.pumpAndSettle();
      expect(find.text('Thử lại'), findsOneWidget);

      games.statusFails = false;
      await t.tap(find.text('Thử lại'));
      await t.pumpAndSettle();
      expect(find.text('Điểm danh +1 xu'), findsOneWidget);
    });
  });
}
