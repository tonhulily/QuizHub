import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/core/design_system/app_theme.dart';
import 'package:quizhub/core/widgets/app_button.dart';
import 'package:quizhub/core/storage/local_storage.dart';
import 'package:quizhub/data/models/auth_session.dart';
import 'package:quizhub/data/models/question_models.dart';
import 'package:quizhub/data/models/session_models.dart';
import 'package:quizhub/data/repositories/comment_repository.dart';
import 'package:quizhub/data/repositories/like_state_store.dart';
import 'package:quizhub/data/repositories/question_bank_repository.dart';
import 'package:quizhub/data/repositories/question_report_store.dart';
import 'package:quizhub/data/repositories/reaction_repository.dart';
import 'package:quizhub/di/locator.dart';
import 'package:quizhub/features/question_bank/view/practice_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_profile.dart';

PracticeQuestion _question(int id) => PracticeQuestion(
  questionId: id,
  content: 'Câu $id',
  answered: true,
  correctAnswer: 'A',
  options: const [
    QuestionOption(key: 'A', text: 'Đúng'),
    QuestionOption(key: 'B', text: 'Sai'),
  ],
);

class _Bank implements QuestionBankRepository {
  @override
  Future<SessionQuestions> sessionQuestions(int sessionId) async =>
      SessionQuestions(
        sessionId: sessionId,
        title: 'Bộ câu hỏi ôn tập Chương 1',
        subjectCode: 'IT4409',
        questions: [_question(1), _question(2)],
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Reactions implements ReactionRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Comments implements CommentRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Font mặc định của test rộng hơn thật nhiều, nên nạp Roboto (kèm sẵn trong
/// Flutter SDK) để đo đúng như trên máy Android.
Future<void> _loadRoboto() async {
  final dir =
      '${Platform.environment['FLUTTER_ROOT']}'
      '/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final weight in ['Regular', 'Medium', 'Bold']) {
    final bytes = File('$dir/Roboto-$weight.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

// QH-QA-020
void main() {
  setUpAll(_loadRoboto);

  setUp(() async {
    await getIt.reset();
    SharedPreferences.setMockInitialValues({});
    final storage = LocalStorage(await SharedPreferences.getInstance());
    getIt.registerSingleton<LikeStateStore>(LikeStateStore(storage));
    getIt.registerSingleton<QuestionReportStore>(QuestionReportStore(storage));
    getIt.registerSingleton<QuestionBankRepository>(_Bank());
    getIt.registerSingleton<ReactionRepository>(_Reactions());
    getIt.registerSingleton<CommentRepository>(_Comments());
  });

  tearDown(getIt.reset);

  void expectFullLabel(WidgetTester tester, String label) {
    final finder = find.descendant(
      of: find.widgetWithText(AppButton, label),
      matching: find.text(label),
    );
    expect(finder.hitTestable(), findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: finder, matching: find.byType(RichText)),
    );
    expect(
      paragraph.size.width,
      greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity)),
      reason: 'nhãn "$label" bị cắt',
    );
  }

  for (final width in [320.0, 360.0, 411.0]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('luyện tập: đọc trọn Đánh giá, Thống kê ở '
          '${width.toInt()} dp, chữ $scale', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(
          withRole(
            UserRole.student,
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: const PracticeView(sessionId: 7),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expectFullLabel(tester, 'Đánh giá');
        expectFullLabel(tester, 'Thống kê');

        // Cỡ chữ mặc định từ 360 dp: hai nút vẫn nằm cùng một hàng
        if (width >= 360 && scale == 1) {
          expect(
            tester.getCenter(find.widgetWithText(AppButton, 'Đánh giá')).dy,
            tester.getCenter(find.widgetWithText(AppButton, 'Thống kê')).dy,
          );
        }

        // Câu 2 cũng vậy
        await tester.tap(find.byTooltip('Câu tiếp'));
        await tester.pumpAndSettle();
        expect(find.text('Câu 2/2'), findsOneWidget);
        expectFullLabel(tester, 'Đánh giá');
        expectFullLabel(tester, 'Thống kê');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
