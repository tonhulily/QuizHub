import 'package:flutter/material.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/core/design_system/app_theme.dart';
import 'package:quizhub/core/network/api_client.dart';
import 'package:quizhub/data/models/cursor_page.dart';
import 'package:quizhub/data/models/question_models.dart';
import 'package:quizhub/data/models/review_models.dart';
import 'package:quizhub/data/models/session_models.dart';
import 'package:quizhub/data/repositories/review_repository.dart';
import 'package:quizhub/di/locator.dart';
import 'package:quizhub/features/question_bank/view/review_queue_view.dart';
import 'package:quizhub/features/question_bank/view/review_session_view.dart';

Map<String, dynamic> _question(
  int id,
  String status, {
  String? code,
  String? reason,
}) => {
  'question_id': id,
  'content': 'Câu hỏi số $id?',
  'image_urls': <String>[],
  'options': [
    {'key': 'A', 'text': 'xanh', 'is_correct': true},
    {'key': 'B', 'text': 'đỏ', 'is_correct': false},
  ],
  'correct_answer': 'A',
  'explanation': null,
  'difficulty': 'EASY',
  'status': status,
  'rejection_code': code,
  'rejection_reason': reason,
};

Map<String, dynamic> _detail({
  String status = 'REVIEWING',
  List<Map<String, dynamic>>? items,
  List<Map<String, dynamic>> warnings = const [],
}) => {
  'session_status': status,
  'items': items ?? [_question(1, 'PENDING'), _question(2, 'PENDING')],
  'duplicate_warnings': warnings,
};

class _FakeReview extends ReviewRepository {
  _FakeReview(this.detailJson) : super(_NoApi());

  Map<String, dynamic> detailJson;
  final calls = <String>[];
  List<int>? approved;
  List<int>? rejected;
  RejectionCode? rejectCode;
  String? rejectReason;

  @override
  Future<ReviewDetail> detail(int sessionId) async =>
      ReviewDetail.fromJson(detailJson);

  @override
  Future<void> approve(List<int> questionIds) async {
    calls.add('approve');
    approved = questionIds;
  }

  @override
  Future<void> reject(
    List<int> questionIds, {
    required RejectionCode code,
    String? reason,
  }) async {
    calls.add('reject');
    rejected = questionIds;
    rejectCode = code;
    rejectReason = reason;
  }

  @override
  Future<void> complete(int sessionId) async => calls.add('complete');

  @override
  Future<CursorPage<ReviewSession>> reviewable({
    String? after,
    int limit = 10,
  }) async => CursorPage(
    items: [
      ReviewSession.fromJson({
        'session_id': 7,
        'title': 'Phiên chương 1',
        'subject_code': 'IT4788',
        'class_code': '171152',
        'semester_name': '20261',
        'status': 'PENDING',
        'author': {'user_id': 1, 'full_name': 'Học viên A'},
      }),
    ],
  );
}

class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

const _session = ReviewSession(sessionId: 7, title: 'Phiên chương 1');

Future<void> _pumpView(
  WidgetTester tester,
  _FakeReview repo, {
  Widget? home,
}) async {
  tester.view
    ..physicalSize = const Size(400, 1600)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await getIt.reset();
  getIt.registerSingleton<ReviewRepository>(repo);
  addTearDown(getIt.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      builder: EasyLoading.init(),
      home: home ?? const ReviewSessionView(session: _session),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('mô hình', () {
    test('gắn cảnh báo trùng vào đúng câu và đếm theo trạng thái', () {
      final d = ReviewDetail.fromJson(
        _detail(
          items: [
            _question(1, 'APPROVED'),
            _question(2, 'PENDING'),
            _question(3, 'REJECTED', code: 'OUT_OF_SCOPE', reason: 'ngoài'),
          ],
          warnings: [
            {
              'question_id': 2,
              'similar_question_id': 1,
              'scope': 'SAME_SESSION',
              'similarity_score': 0.9672,
              'matched_snippet': 'Câu hỏi số 1?',
            },
          ],
        ),
      );
      expect(d.status, SessionStatus.reviewing);
      expect(d.readOnly, isFalse);
      expect(d.count(QuestionStatus.approved), 1);
      expect(d.pendingIds, [2]);
      expect(d.questions[0].duplicates, isEmpty);
      expect(d.questions[1].duplicates.single.similarQuestionId, 1);
      expect(d.questions[1].duplicates.single.sameSession, isTrue);
      expect(d.questions[2].rejectionCode, RejectionCode.outOfScope);
    });

    test('phiên đã chốt (RESOLVED) là chỉ đọc', () {
      expect(ReviewDetail.fromJson(_detail(status: 'RESOLVED')).readOnly, true);
    });
  });

  group('màn duyệt phiên', () {
    testWidgets('hiện các câu, bấm Duyệt gửi đúng question_ids', (
      tester,
    ) async {
      final repo = _FakeReview(_detail());
      await _pumpView(tester, repo);

      expect(find.text('Câu hỏi số 1?'), findsOneWidget);
      expect(find.text('Câu hỏi số 2?'), findsOneWidget);
      // Giảng viên đang duyệt được nhờ AI chỉnh từng câu
      expect(find.text('AI gợi ý'), findsNWidgets(2));

      await tester.tap(find.text('Duyệt').first);
      await tester.pumpAndSettle();
      expect(repo.approved, [1]);
    });

    testWidgets('Từ chối: chọn lý do và ghi chú rồi gửi đúng mã', (
      tester,
    ) async {
      final repo = _FakeReview(_detail());
      await _pumpView(tester, repo);

      await tester.tap(find.text('Từ chối').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đáp án sai'));
      await tester.enterText(find.byType(TextField), '  sai đáp án B  ');
      await tester.tap(find.text('Từ chối câu hỏi'));
      await tester.pumpAndSettle();

      expect(repo.rejected, [1]);
      expect(repo.rejectCode, RejectionCode.incorrectAnswer);
      expect(repo.rejectReason?.trim(), 'sai đáp án B');
    });

    testWidgets('Duyệt các câu còn lại chỉ gửi câu đang chờ', (tester) async {
      final repo = _FakeReview(
        _detail(items: [_question(1, 'APPROVED'), _question(2, 'PENDING')]),
      );
      await _pumpView(tester, repo);

      await tester.tap(find.text('Duyệt 1 câu còn lại'));
      await tester.pumpAndSettle();
      expect(repo.approved, [2]);
    });

    testWidgets('Chốt duyệt cần xác nhận rồi mới gọi complete-review', (
      tester,
    ) async {
      final repo = _FakeReview(_detail());
      await _pumpView(tester, repo);

      await tester.tap(find.text('Chốt duyệt'));
      await tester.pumpAndSettle();
      expect(repo.calls, isNot(contains('complete')));
      expect(find.textContaining('Còn 2 câu chưa xử lý'), findsOneWidget);

      await tester.tap(find.text('Chốt duyệt').last);
      await tester.pumpAndSettle();
      expect(repo.calls, contains('complete'));
    });

    testWidgets('phiên đã chốt: không có nút Duyệt / Từ chối / Chốt', (
      tester,
    ) async {
      final repo = _FakeReview(
        _detail(
          status: 'RESOLVED',
          items: [_question(1, 'REJECTED', code: 'DUPLICATE', reason: 'trùng')],
        ),
      );
      await _pumpView(tester, repo);

      expect(find.text('Duyệt'), findsNothing);
      expect(find.text('Từ chối'), findsNothing);
      expect(find.text('Chốt duyệt'), findsNothing);
      expect(find.text('AI gợi ý'), findsNothing);
      expect(find.text('Trùng với câu khác'), findsOneWidget);
      expect(find.text('trùng'), findsOneWidget);
    });

    testWidgets('hiện cảnh báo giống câu khác kèm phần trăm', (tester) async {
      final repo = _FakeReview(
        _detail(
          warnings: [
            {
              'question_id': 2,
              'similar_question_id': 1,
              'scope': 'SAME_SESSION',
              'similarity_score': 0.9672,
              'matched_snippet': 'Câu hỏi số 1?',
            },
          ],
        ),
      );
      await _pumpView(tester, repo);
      expect(find.text('Giống câu #1 - cùng phiên (97%)'), findsOneWidget);
    });
  });

  testWidgets('danh sách chờ duyệt hiện phiên, lớp và người đề xuất', (
    tester,
  ) async {
    await _pumpView(
      tester,
      _FakeReview(_detail()),
      home: const ReviewQueueView(),
    );
    expect(find.text('Phiên chương 1'), findsOneWidget);
    expect(find.textContaining('Lớp 171152'), findsOneWidget);
    expect(find.textContaining('Học viên A'), findsOneWidget);
  });
}
