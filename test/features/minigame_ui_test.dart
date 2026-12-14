import 'package:flutter/material.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/core/design_system/app_theme.dart';
import 'package:quizhub/core/network/api_exception.dart';
import 'package:quizhub/core/router/app_router.dart';
import 'package:quizhub/data/models/auth_session.dart';
import 'package:quizhub/data/models/cursor_page.dart';
import 'package:quizhub/data/models/game_models.dart';
import 'package:quizhub/data/models/subject_model.dart';
import 'package:quizhub/data/repositories/game_repository.dart';
import 'package:quizhub/data/repositories/subject_repository.dart';
import 'package:quizhub/di/locator.dart';
import 'package:quizhub/features/minigame/view/game1_view.dart';
import 'package:quizhub/features/minigame/view/game4_view.dart';
import 'package:quizhub/features/minigame/view/leaderboard_view.dart';
import 'package:quizhub/features/minigame/view/minigame_hub_view.dart';
import 'package:quizhub/features/minigame/view/my_predictions_view.dart';
import 'package:quizhub/features/minigame/widgets/game_widgets.dart';

import '../helpers/fake_profile.dart';

/// GameRepository trong RAM: chặn cược trùng như server (409).
class _FakeGames implements GameRepository {
  final List<GamePrediction> placed = [];
  final Set<int> game1Done = {};

  GamePrediction _add(GameType type, int targetId, Map<String, dynamic> d) {
    final p = GamePrediction(
      predictionId: placed.length + 1,
      gameType: type,
      targetId: targetId,
      predictionData: d,
      createdAt: DateTime.now(),
    );
    placed.insert(0, p);
    return p;
  }

  static const _conflict = ApiException(
    type: ApiErrorType.business,
    statusCode: 409,
    message: 'Bạn đã đặt cược rồi',
  );

  @override
  Future<List<Game1Class>> game1Classes() async => [
    for (final id in [100, 101])
      Game1Class(
        courseClassId: id,
        classCode: 'L$id',
        subjectName: 'Môn $id',
        alreadyPredicted: game1Done.contains(id),
        predictedCount: placed
            .where(
              (p) => p.gameType == GameType.participants && p.targetId == id,
            )
            .map((p) => p.predictionData['predicted_count'] as int)
            .firstOrNull,
      ),
  ];

  @override
  Future<GamePrediction> predictParticipants({
    required int courseClassId,
    required int predictedCount,
  }) async {
    if (!game1Done.add(courseClassId)) throw _conflict;
    return _add(GameType.participants, courseClassId, {
      'predicted_count': predictedCount,
    });
  }

  @override
  Future<GamePrediction> predictBankSize({
    required int subjectId,
    required int predictedBankSize,
  }) async {
    if (placed.any(
      (p) => p.gameType == GameType.bankSize && p.targetId == subjectId,
    )) {
      throw _conflict;
    }
    return _add(GameType.bankSize, subjectId, {
      'predicted_bank_size': predictedBankSize,
    });
  }

  @override
  Future<CursorPage<GamePrediction>> myPredictions({
    String? after,
    int limit = 20,
  }) async => CursorPage(items: List.of(placed));

  @override
  Future<Leaderboard> leaderboard({
    LeaderboardPeriod period = LeaderboardPeriod.semester,
    int? subjectId,
    int limit = 50,
  }) async => const Leaderboard(
    entries: [
      LeaderboardEntry(
        rank: 1,
        userId: 2,
        fullName: 'Lê Thu Hà',
        totalPoints: 90,
      ),
    ],
    myRank: MyRank(
      rank: 3,
      totalPoints: 40,
      topPercent: 5,
      totalParticipants: 60,
    ),
  );

  @override
  Future<CheckInStatus> checkInStatus() async =>
      const CheckInStatus(currentStreak: 0, checkedInToday: false);

  @override
  Future<Game6Session?> game6ActiveSession() async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSubjects implements SubjectRepository {
  /// Số lần tải môn còn bị lỗi (giả lập API trả 404).
  int failures = 0;

  @override
  Future<List<SubjectModel>> enrolled({bool currentSemester = false}) async {
    if (failures > 0) {
      failures--;
      throw const ApiException(
        type: ApiErrorType.notFound,
        message: 'Resource not found',
        statusCode: 404,
      );
    }
    return const [
      SubjectModel(subjectId: 10, code: 'IT3011', name: 'CTDL & TT'),
      SubjectModel(subjectId: 11, code: 'IT3070', name: 'Hệ điều hành'),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(Widget home) => withRole(
  UserRole.student,
  MaterialApp(
    theme: AppTheme.lightTheme,
    builder: EasyLoading.init(),
    onGenerateRoute: AppRouter.onGenerateRoute,
    home: home,
  ),
);

/// Gõ [value] vào ô nhập của hộp thoại dự đoán rồi bấm chốt.
Future<void> _answer(WidgetTester tester, String value) async {
  await tester.enterText(find.byType(TextFormField).first, value);
  await tester.tap(find.text('Chốt dự đoán'));
  await tester.pumpAndSettle();
}

void main() {
  late _FakeGames games;
  late _FakeSubjects subjects;

  setUp(() async {
    await getIt.reset();
    games = _FakeGames();
    subjects = _FakeSubjects();
    getIt
      ..registerSingleton<GameRepository>(games)
      ..registerSingleton<SubjectRepository>(subjects);
  });

  tearDown(getIt.reset);

  for (final (resolved, correct, chip) in [
    (false, false, 'Chờ thẩm định'),
    (true, true, 'Được xác nhận lỗi'),
    (true, false, 'Bị từ chối'),
  ]) {
    testWidgets('lịch sử: báo lỗi hiện "$chip"', (tester) async {
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: PredictionTile(
              prediction: GamePrediction(
                predictionId: 1,
                gameType: GameType.reportError,
                targetType: 'QUESTION',
                targetId: 105,
                predictionData: const {'description': 'Sai đáp án'},
                resolved: resolved,
                isCorrect: correct,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text(chip), findsOneWidget);
      expect(find.text('Bạn báo: Sai đáp án'), findsOneWidget);
      expect(find.text('Câu hỏi #105'), findsOneWidget);
      expect(find.textContaining('Bạn đoán'), findsNothing);
      expect(
        find.textContaining('được cộng điểm'),
        resolved && correct ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('màn Minigame: thứ hạng + 3 game, mở được Game 1', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const MinigameHubView()));
    await tester.pumpAndSettle();

    expect(find.text('Thứ hạng của bạn'), findsOneWidget);
    expect(find.text("#3"), findsOneWidget);
    expect(find.text('MINIGAME 1'), findsOneWidget);
    expect(find.text('MINIGAME 2'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('MINIGAME 4'), 200);
    expect(find.text('MINIGAME 4'), findsOneWidget);

    await tester.ensureVisible(find.text('Đoán số người đề xuất'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đoán số người đề xuất'));
    await tester.pumpAndSettle();
    expect(find.byType(Game1View), findsOneWidget);
  });

  // QH-QA-016: máy 360dp ngang, Minigame 2 tràn ở hàng chip thưởng + "Chọn phiên".
  for (final scale in [1.0, 1.3]) {
    testWidgets('màn Minigame không tràn ở 360dp, chữ ×$scale', (tester) async {
      tester.view
        ..physicalSize = const Size(360, 3000)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(_app(const MinigameHubView()));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('MINIGAME 4'), 200);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Chọn phiên'), findsOneWidget);
      expect(find.text('Điểm cộng khi đoán chính xác'), findsOneWidget);
    });
  }

  testWidgets('Game 1: nhập sai thì báo lỗi, chốt xong lớp hiện đã đoán', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const Game1View()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dự đoán cho ngày mai').first);
    await tester.pumpAndSettle();

    await _answer(tester, '0');
    expect(find.text('Tối thiểu 1'), findsOneWidget);

    await _answer(tester, '8');
    expect(find.text('Đã đoán 8 người cho ngày mai'), findsOneWidget);
  });

  testWidgets('Game 4: chốt xong môn hiện số đã đoán, không đoán lại được', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const Game4View()));
    await tester.pumpAndSettle();

    final buttons = find.text('Dự đoán');
    final before = buttons.evaluate().length;
    expect(before, greaterThan(0));

    await tester.tap(buttons.first);
    await tester.pumpAndSettle();
    await _answer(tester, '300');

    expect(find.text('Bạn đoán: 300 câu hỏi'), findsOneWidget);
    expect(find.text('Chờ kết quả'), findsOneWidget);
    expect(find.text('Dự đoán').evaluate().length, before - 1);
  });

  testWidgets('Xếp hạng theo môn: tải môn lỗi thì báo lỗi + Thử lại', (
    tester,
  ) async {
    subjects.failures = 1;
    await tester.pumpWidget(_app(const LeaderboardView()));
    await tester.pumpAndSettle();

    await tester.tap(find.text(LeaderboardPeriod.subject.label));
    await tester.pumpAndSettle();
    expect(find.text('Chọn một môn học'), findsNothing);
    expect(find.text('Thử lại'), findsOneWidget);

    // Thử lại thành công: tự chọn môn đầu tiên và hiện bảng
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('Thử lại'), findsNothing);
    expect(find.text('IT3011'), findsOneWidget);
    expect(find.text('Chọn một môn học'), findsNothing);
  });

  testWidgets('Lịch sử dự đoán: Minigame 3, 5, 6 hiện đúng nhãn và kết quả', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    games.placed.addAll([
      const GamePrediction(
        predictionId: 3,
        gameType: GameType.authorConfidence,
        resolved: true,
        actualData: {
          'outcome': 'INSUFFICIENT_RATINGS',
          'matched_count': 2,
          'unmatched_count': 1,
          'questions': [
            {
              'question_code': 'Q007',
              'order': 1,
              'confidence': 3,
              'average_rating': 2.5,
              'rating_count': 2,
              'verdict': 'UNMATCHED',
            },
          ],
        },
      ),
      const GamePrediction(
        predictionId: 5,
        gameType: GameType.reportError,
        predictionData: {'question_code': 'Q009', 'reason': 'Sai đáp án'},
      ),
      const GamePrediction(
        predictionId: 55,
        gameType: GameType.reportError,
        resolved: true,
        isCorrect: true,
        actualData: {'points': 3},
      ),
      const GamePrediction(
        predictionId: 6,
        gameType: GameType.llmIdentification,
        resolved: true,
        predictionData: {
          'selected_llm_question_ids': [1, 2, 3],
        },
      ),
    ]);
    await tester.pumpWidget(_app(const MyPredictionsView()));
    await tester.pumpAndSettle();

    // Minigame 3
    expect(find.text('Chưa đủ đánh giá'), findsOneWidget);
    expect(find.text('Khớp 2 câu · Không khớp 1 câu'), findsOneWidget);
    // Minigame 5
    expect(find.text('Chờ thẩm định'), findsOneWidget);
    expect(find.text('Câu đã báo lỗi: Q009'), findsOneWidget);
    expect(find.text('Bạn báo: Sai đáp án'), findsOneWidget);
    expect(find.text('Được xác nhận lỗi'), findsOneWidget);
    expect(find.text('Được cộng +3 điểm cho người báo'), findsOneWidget);
    // Minigame 6
    expect(find.text('Đã chọn 3 câu do AI tạo'), findsOneWidget);
    expect(find.text('Sai'), findsOneWidget);

    // Chạm lượt Minigame 3 để xem từng câu
    await tester.tap(find.text('Xem từng câu ›'));
    await tester.pumpAndSettle();
    expect(find.text('Kết quả Minigame 3'), findsOneWidget);
    expect(find.text('Q007'), findsOneWidget);
    expect(find.text('Câu 1'), findsWidgets);
    expect(find.text('2.5'), findsOneWidget);
    expect(find.text('Không khớp'), findsWidgets);
  });
}
