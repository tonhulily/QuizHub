import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quizhub/core/config/app_config.dart';
import 'package:quizhub/core/design_system/app_icons.dart';
import 'package:quizhub/core/design_system/app_theme.dart';
import 'package:quizhub/core/widgets/app_button.dart';
import 'package:quizhub/core/network/api_exception.dart';
import 'package:quizhub/core/storage/local_storage.dart';
import 'package:quizhub/data/models/cursor_page.dart';
import 'package:quizhub/data/models/question_models.dart';
import 'package:quizhub/data/models/session_models.dart';
import 'package:quizhub/data/models/subject_model.dart';
import 'package:quizhub/data/repositories/question_bank_repository.dart';
import 'package:quizhub/data/repositories/subject_repository.dart';
import 'package:quizhub/data/repositories/submission_repository.dart';
import 'package:quizhub/data/repositories/user_directory.dart';
import 'package:quizhub/data/repositories/user_repository.dart';
import 'package:quizhub/data/models/profile_model.dart';
import 'package:quizhub/di/locator.dart';
import 'package:quizhub/data/models/comment_model.dart';
import 'package:quizhub/data/models/react_result.dart';
import 'package:quizhub/data/repositories/comment_repository.dart';
import 'package:quizhub/data/repositories/like_state_store.dart';
import 'package:quizhub/data/repositories/question_report_store.dart';
import 'package:quizhub/data/repositories/reaction_repository.dart';
import 'package:quizhub/features/question_bank/view/submission_detail_view.dart';
import 'package:quizhub/data/models/auth_session.dart';
import 'package:quizhub/features/question_bank/cubit/load_cubit.dart';
import 'package:quizhub/features/question_bank/cubit/practice_cubit.dart';
import 'package:quizhub/features/question_bank/cubit/submission_form_cubit.dart';
import 'package:quizhub/features/question_bank/view/practice_view.dart';
import 'package:quizhub/features/question_bank/view/question_reports_view.dart';
import 'package:quizhub/features/question_bank/view/question_stats_view.dart';
import 'package:quizhub/features/question_bank/widgets/rating_sheet.dart';
import 'package:quizhub/features/question_bank/view/submission_form_view.dart';
import 'package:quizhub/features/question_bank/import/question_import_ui.dart';
import 'package:quizhub/features/question_bank/import/question_txt_parser.dart';
import 'package:quizhub/features/question_bank/view/import_review_view.dart';

import '../helpers/fake_profile.dart';

// ---------------------------------------------------------------- dữ liệu

QuestionDraft _q({
  String content = 'Độ phức tạp tìm kiếm trên bảng băm?',
  List<QuestionOption>? options,
}) => QuestionDraft(
  content: content,
  options:
      options ??
      const [
        QuestionOption(key: 'A', text: 'O(1)', isCorrect: true),
        QuestionOption(key: 'B', text: 'O(n)', isCorrect: false),
      ],
);

/// Server bắt buộc tối thiểu 3 câu: [questions] không rỗng thì được bù thêm
/// câu hợp lệ ở cuối để lỗi (nếu có) vẫn nằm ở câu đang kiểm tra.
SessionDraft _draft({
  int courseClassId = 100,
  String title = 'Bảng băm',
  String? sourceUrl,
  List<QuestionDraft>? questions,
}) {
  final qs = questions ?? [_q()];
  return SessionDraft(
    courseClassId: courseClassId,
    title: title,
    sourceUrl: sourceUrl,
    questions: qs.isEmpty
        ? qs
        : [
            ...qs,
            for (var i = qs.length; i < SubmissionLimits.minQuestions; i++)
              _q(),
          ],
  );
}

PracticeQuestion _practice(
  int id, {
  bool answered = false,
  QuestionSource source = QuestionSource.human,
}) => PracticeQuestion(
  questionId: id,
  source: source,
  content: 'Câu $id',
  updatedAtRaw: '2026-10-20T08:00:00Z',
  answered: answered,
  correctAnswer: answered ? 'A' : null,
  options: const [
    QuestionOption(key: 'A', text: 'Đúng'),
    QuestionOption(key: 'B', text: 'Sai'),
  ],
);

// ---------------------------------------------------------------- repo giả

class _FakeBank implements QuestionBankRepository {
  List<PracticeQuestion> questions;
  final List<(int, List<String>, String?)> answers = [];
  ApiException? answerError;

  _FakeBank(this.questions);

  @override
  Future<SessionQuestions> sessionQuestions(int sessionId) async =>
      SessionQuestions(
        sessionId: sessionId,
        title: 'Phiên mẫu',
        subjectCode: 'IT3011',
        questions: questions,
      );

  @override
  Future<AnswerResult> answer(
    int questionId,
    List<String> selectedKeys, {
    String? questionUpdatedAt,
  }) async {
    answers.add((questionId, selectedKeys, questionUpdatedAt));
    final e = answerError;
    if (e != null) throw e;
    return AnswerResult(
      isCorrect: selectedKeys.first == 'A',
      correctAnswer: 'A',
      explanation: 'Vì A đúng.',
    );
  }

  @override
  Future<RateResult> rate(
    int questionId, {
    required int rating,
    String? comment,
  }) async => const RateResult(avgRating: 3, ratingCount: 1);

  final List<(int, String)> reports = [];
  ApiException? reportError;

  @override
  Future<void> report(int questionId, String description) async {
    final e = reportError;
    if (e != null) throw e;
    reports.add((questionId, description.trim()));
  }

  List<ErrorReportTicket> tickets = const [];

  @override
  Future<ErrorReportDetail> errorReports(int questionId) async =>
      ErrorReportDetail(
        questionId: questionId,
        content: 'Nội dung câu bị báo',
        options: const [
          QuestionOption(key: 'A', text: 'Phương án sai'),
          QuestionOption(key: 'B', text: 'Phương án đúng', isCorrect: true),
        ],
        explanation: 'Vì B đúng',
        subjectName: 'Lập trình di động',
        classCode: '171149',
        reports: tickets,
      );

  final List<(int, String, bool, String?)> ticketReviews = [];

  @override
  Future<void> reviewErrorReport(
    int questionId,
    String reportKey, {
    required bool confirmed,
    String? notes,
  }) async => ticketReviews.add((questionId, reportKey, confirmed, notes));

  List<RatingItem> ratingItems = const [];

  @override
  Future<QuestionStatistics> statistics(int questionId) async =>
      const QuestionStatistics(
        totalAnswers: 4,
        correctRate: 0.5,
        optionDistribution: {'A': 2, 'B': 2},
        avgRating: 2,
        totalRatings: 2,
        ratingDistribution: {0: 1, 2: 1},
      );

  @override
  Future<CursorPage<RatingItem>> ratings(
    int questionId, {
    String? after,
    int limit = AppConfig.defaultPageSize,
  }) async => CursorPage(items: ratingItems);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// `GET /users/{id}`: người #5 có hồ sơ, người khác lỗi; đếm số lần gọi.
class _FakeUsers implements UserRepository {
  final Map<int, int> calls = {};

  @override
  Future<ProfileModel> getUser(int userId) async {
    calls[userId] = (calls[userId] ?? 0) + 1;
    if (userId == 5) {
      return const ProfileModel(userId: 5, fullName: 'Trần Thị B');
    }
    throw const ApiException(type: ApiErrorType.notFound, message: '404');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// `POST /react`: ghi lại đối tượng đã thích, trả số của server.
class _FakeReactions implements ReactionRepository {
  final List<(TargetType, int)> toggled = [];

  @override
  Future<ReactResult> toggleLike({
    required TargetType targetType,
    required int targetId,
  }) async {
    toggled.add((targetType, targetId));
    return const ReactResult(myReaction: 'LIKE', totalCount: 3);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// `GET /comments`: chưa có bình luận nào; ghi lại đối tượng được hỏi.
class _FakeComments implements CommentRepository {
  final List<(TargetType, int)> listed = [];

  @override
  Future<CursorPage<CommentModel>> list({
    required TargetType targetType,
    required int targetId,
    int? parentCommentId,
    bool newestFirst = true,
    String? after,
    int limit = 20,
  }) async {
    listed.add((targetType, targetId));
    return const CursorPage();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSubjects implements SubjectRepository {
  @override
  Future<List<SubjectTopic>> topics(int subjectId) async => const [
    SubjectTopic(id: 7, name: 'Cây nhị phân'),
  ];

  @override
  Future<List<EnrolledCourseClass>> enrolledClasses() async => const [
    EnrolledCourseClass(
      courseClassId: 100,
      classCode: '171146',
      subjectId: 10,
      subjectCode: 'IT3011',
      subjectName: 'CTDL & TT',
      activeSemester: true,
      canPropose: true,
    ),
    // Lớp học kỳ cũ: không được chọn trong form đề xuất
    EnrolledCourseClass(
      courseClassId: 90,
      classCode: '160001',
      subjectId: 12,
      subjectCode: 'IT3180',
      subjectName: 'CNPM',
    ),
  ];

  @override
  Future<List<SubjectModel>> enrolled({bool currentSemester = false}) async =>
      const [SubjectModel(subjectId: 10, code: 'IT3011', name: 'CTDL & TT')];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSubmissions implements SubmissionRepository {
  final List<SessionDraft> proposed = [];
  SessionStatus status = SessionStatus.resolved;

  @override
  Future<SubmissionDetail> detail(int sessionId) async => SubmissionDetail(
    sessionId: sessionId,
    title: 'Bảng băm',
    status: status,
    questions: const [
      SubmissionQuestion(
        questionId: 301,
        content: 'Đụng độ là gì?',
        reactCount: 2,
        commentCount: 1,
        options: [
          QuestionOption(key: 'A', text: 'Hai khoá cùng ô', isCorrect: true),
          QuestionOption(key: 'B', text: 'Bảng đầy', isCorrect: false),
        ],
      ),
    ],
  );

  @override
  Future<ProposeResult> propose(SessionDraft draft) async {
    proposed.add(draft);
    return const ProposeResult(sessionId: 1);
  }

  @override
  Future<CursorPage<SubmissionSummary>> mySubmissions({
    String? after,
    int limit = AppConfig.defaultPageSize,
    int? subjectId,
    SessionStatus? status,
  }) async => const CursorPage();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('validateSessionDraft', () {
    test('phiên hợp lệ thì không báo lỗi', () {
      expect(validateSessionDraft(_draft()), isNull);
    });

    test('bắt buộc lớp học phần, tiêu đề và ít nhất 3 câu', () {
      expect(
        validateSessionDraft(_draft(courseClassId: 0)),
        'Hãy chọn lớp học phần.',
      );
      expect(
        validateSessionDraft(_draft(title: '   ')),
        'Hãy nhập tiêu đề phiên.',
      );
      expect(
        validateSessionDraft(_draft(questions: [])),
        'Phiên phải có ít nhất 3 câu hỏi.',
      );
      expect(
        validateSessionDraft(
          SessionDraft(courseClassId: 100, title: 'A', questions: [_q(), _q()]),
        ),
        'Phiên phải có ít nhất 3 câu hỏi.',
      );
    });

    test('link nguồn phải là http(s)', () {
      expect(validateSessionDraft(_draft(sourceUrl: 'abc')), contains('http'));
      expect(
        validateSessionDraft(_draft(sourceUrl: 'https://hust.edu.vn')),
        isNull,
      );
    });

    test('câu hỏi: nội dung, phương án trống / trùng, đúng một đáp án', () {
      String? check(QuestionDraft q) =>
          validateSessionDraft(_draft(questions: [q]));

      expect(check(_q(content: ' ')), startsWith('Câu 1: hãy nhập nội dung'));
      expect(
        check(
          _q(
            options: const [
              QuestionOption(key: 'A', text: 'x', isCorrect: true),
            ],
          ),
        ),
        contains('ít nhất 2 phương án'),
      );
      expect(
        check(
          _q(
            options: const [
              QuestionOption(key: 'A', text: 'x', isCorrect: true),
              QuestionOption(key: 'B', text: ' '),
            ],
          ),
        ),
        contains('phương án B đang để trống'),
      );
      expect(
        check(
          _q(
            options: const [
              QuestionOption(key: 'A', text: 'O(1)', isCorrect: true),
              QuestionOption(key: 'B', text: 'o(1) '),
            ],
          ),
        ),
        contains('trùng nhau'),
      );
      expect(
        check(
          _q(
            options: const [
              QuestionOption(key: 'A', text: 'x', isCorrect: true),
              QuestionOption(key: 'B', text: 'y', isCorrect: true),
            ],
          ),
        ),
        contains('đúng một đáp án đúng'),
      );
      expect(
        check(_q(content: List.filled(501, 'từ').join(' '))),
        contains('500 từ'),
      );
    });

    // QH-QA-002: hai phương án chỉ có ảnh (text rỗng) không bị báo trùng
    test('phương án chỉ có ảnh thì hợp lệ', () {
      expect(
        validateSessionDraft(
          _draft(
            questions: [
              _q(
                options: const [
                  QuestionOption(
                    key: 'A',
                    text: '',
                    mediaUrl: 'https://img/a.png',
                    isCorrect: true,
                  ),
                  QuestionOption(
                    key: 'B',
                    text: '',
                    mediaUrl: 'https://img/b.png',
                  ),
                ],
              ),
            ],
          ),
        ),
        isNull,
      );
    });
  });

  group('checkSessionDraft: chỉ ra ô bị lỗi', () {
    test('lỗi thông tin phiên không gắn với câu nào', () {
      final i = checkSessionDraft(_draft(title: ' '))!;
      expect(i.field, DraftField.title);
      expect(i.question, isNull);
    });

    test('phương án trống / trùng chỉ đúng phương án đó', () {
      final empty = checkSessionDraft(
        _draft(
          questions: [
            _q(),
            _q(
              options: const [
                QuestionOption(key: 'A', text: 'x', isCorrect: true),
                QuestionOption(key: 'B', text: ' '),
              ],
            ),
          ],
        ),
      )!;
      expect(empty.field, DraftField.options);
      expect((empty.question, empty.option), (1, 1));

      final dup = checkSessionDraft(
        _draft(
          questions: [
            _q(
              options: const [
                QuestionOption(key: 'A', text: 'O(1)', isCorrect: true),
                QuestionOption(key: 'B', text: 'O(n)'),
                QuestionOption(key: 'C', text: 'o(1)'),
              ],
            ),
          ],
        ),
      )!;
      expect((dup.field, dup.option), (DraftField.options, 2));
    });

    test('chưa chọn đáp án đúng thì báo ở nhóm phương án', () {
      final i = checkSessionDraft(
        _draft(
          questions: [
            _q(
              options: const [
                QuestionOption(key: 'A', text: 'x'),
                QuestionOption(key: 'B', text: 'y'),
              ],
            ),
          ],
        ),
      )!;
      expect((i.field, i.question, i.option), (DraftField.correct, 0, null));
    });
  });

  group('UserDirectory', () {
    test(
      'mỗi người chỉ gọi API một lần; lỗi thì null và lần sau thử lại',
      () async {
        final users = _FakeUsers();
        final dir = UserDirectory(users);

        final both = await Future.wait([dir.lookup(5), dir.lookup(5)]);
        expect(both.map((p) => p?.fullName), ['Trần Thị B', 'Trần Thị B']);
        expect(users.calls[5], 1);

        expect(await dir.lookup(6), isNull);
        expect(await dir.lookup(6), isNull);
        expect(users.calls[6], 2);
      },
    );
  });

  // QH-QA-001: rời màn hình trước khi tải xong thì không emit sau close()
  group('LoadCubit', () {
    test('tải xong sau khi đã đóng thì bỏ qua, không ném lỗi', () async {
      final gate = Completer<int>();
      final cubit = LoadCubit<int>(() => gate.future);
      final loading = cubit.load();
      await cubit.close();
      gate.complete(1);
      await expectLater(loading, completes);
    });

    test('lỗi tải sau khi đã đóng cũng bỏ qua', () async {
      final gate = Completer<int>();
      final cubit = LoadCubit<int>(() => gate.future);
      final loading = cubit.load();
      await cubit.close();
      gate.completeError(
        const ApiException(type: ApiErrorType.server, message: 'lỗi'),
      );
      await expectLater(loading, completes);
    });
  });

  group('PracticeCubit', () {
    test('mở phiên thì nhảy tới câu đầu tiên chưa làm', () async {
      final cubit = PracticeCubit(
        _FakeBank([_practice(1, answered: true), _practice(2)]),
        7,
      );
      await cubit.load();
      expect(cubit.state.status, LoadStatus.loaded);
      expect(cubit.state.index, 1);
      expect(cubit.state.answeredCount, 1);
    });

    test('mở từ kết quả tìm câu hỏi thì nhảy tới câu đó', () async {
      final cubit = PracticeCubit(
        _FakeBank([_practice(1), _practice(2), _practice(3)]),
        7,
        focusQuestionId: 3,
      );
      await cubit.load();
      expect(cubit.state.index, 2);
    });

    test('chưa chọn đáp án thì không gọi API', () async {
      final bank = _FakeBank([_practice(1)]);
      final cubit = PracticeCubit(bank, 7);
      await cubit.load();
      final e = await cubit.submit();
      expect(e?.type, ApiErrorType.validation);
      expect(bank.answers, isEmpty);
    });

    test('nộp gửi updated_at, lưu kết quả và khoá câu', () async {
      final bank = _FakeBank([_practice(1)]);
      final cubit = PracticeCubit(bank, 7);
      await cubit.load();
      cubit.select('B');
      expect(await cubit.submit(), isNull);

      final (id, keys, updatedAt) = bank.answers.single;
      expect(id, 1);
      expect(keys, ['B']);
      expect(updatedAt, '2026-10-20T08:00:00Z');
      final q = cubit.state.current!;
      expect(q.answered, isTrue);
      expect(cubit.state.results[1]!.isCorrect, isFalse);
      expect(cubit.state.correctKeysOf(q), ['A']);

      // Câu đã nộp thì không đổi lựa chọn, không nộp lại được
      cubit.select('A');
      expect(cubit.state.selected[1], 'B');
      expect(await cubit.submit(), isNull);
      expect(bank.answers, hasLength(1));
    });

    test('409 (đã trả lời ở nơi khác) thì tải lại phiên', () async {
      final bank = _FakeBank([_practice(1)])
        ..answerError = const ApiException(
          type: ApiErrorType.server,
          message: 'conflict',
          statusCode: 409,
        );
      final cubit = PracticeCubit(bank, 7);
      await cubit.load();
      cubit.select('A');
      bank.questions = [_practice(1, answered: true)];

      final e = await cubit.submit();
      expect(e?.message, 'Bạn đã trả lời câu này rồi.');
      expect(cubit.state.current!.answered, isTrue);
      expect(cubit.state.submitting, isFalse);
    });

    test('đánh giá xong thì đánh dấu đã đánh giá', () async {
      final cubit = PracticeCubit(_FakeBank([_practice(1, answered: true)]), 7);
      await cubit.load();
      expect(await cubit.rate(rating: 4), isNull);
      expect(cubit.state.current!.rated, isTrue);
    });
  });

  group('màn hình', () {
    late _FakeSubmissions submissions;

    setUp(() async {
      await getIt.reset();
      submissions = _FakeSubmissions();
      getIt.registerSingleton<SubmissionRepository>(submissions);
      getIt.registerSingleton<SubjectRepository>(_FakeSubjects());
      SharedPreferences.setMockInitialValues({});
      final storage = LocalStorage(await SharedPreferences.getInstance());
      getIt.registerSingleton<LikeStateStore>(LikeStateStore(storage));
      getIt.registerSingleton<QuestionReportStore>(
        QuestionReportStore(storage),
      );
    });

    tearDown(getIt.reset);

    Widget app(Widget home, {UserRole role = UserRole.student}) => withRole(
      role,
      MaterialApp(
        theme: AppTheme.lightTheme,
        builder: EasyLoading.init(),
        home: home,
      ),
    );
    // QH-QA-021
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('form: ô Thêm ảnh không tràn ở 320 dp, chữ $scale', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(app(const SubmissionFormView()));
        await tester.pumpAndSettle();

        final label = find.text('Thêm ảnh');
        await tester.ensureVisible(label);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final tile = tester.getRect(
          find.ancestor(of: label, matching: find.byType(InkWell)).first,
        );
        final text = tester.getRect(label);
        expect(tile.expandToInclude(text), tile, reason: 'nhãn ra ngoài ô');
        expect(tile.width, greaterThanOrEqualTo(76));
        expect(tile.height, greaterThanOrEqualTo(76));
        expect(tile.right, lessThanOrEqualTo(320));

        // Phần còn lại của form cũng không tràn
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        for (var y = 0.0; y < position.maxScrollExtent; y += 300) {
          position.jumpTo(y);
          await tester.pump();
        }
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('form: bấm gửi ở cuối trang thì tự cuộn tới trường lỗi', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(384, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(const SubmissionFormView()));
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      final error = find.text('Hãy chọn lớp học phần.');

      for (final label in ['Gửi', 'Gửi đề xuất']) {
        for (var i = 0; i < 10 && position.extentAfter > 0; i++) {
          position.jumpTo(position.maxScrollExtent);
          await tester.pumpAndSettle();
        }
        expect(position.pixels, greaterThan(640));
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(error.hitTestable(), findsOneWidget, reason: label);
      }
      expect(submissions.proposed, isEmpty);
    });

    testWidgets('form: gửi khi thiếu dữ liệu thì báo lỗi, không gọi API', (
      tester,
    ) async {
      await tester.pumpWidget(app(const SubmissionFormView()));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, 'Gửi'));
      await tester.pump();

      expect(find.text('Hãy chọn lớp học phần.'), findsOneWidget);
      expect(submissions.proposed, isEmpty);
    });

    testWidgets('form: câu mới không chọn sẵn đáp án đúng', (tester) async {
      await tester.pumpWidget(app(const SubmissionFormView()));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Chọn A là đáp án đúng'), findsOneWidget);
      expect(find.byIcon(AppIcons.success), findsNothing);
    });

    testWidgets('thống kê: nhãn mức đánh giá đúng và không bị cắt', (
      tester,
    ) async {
      getIt.registerSingleton<QuestionBankRepository>(_FakeBank(const []));
      getIt.registerSingleton<UserDirectory>(UserDirectory(_FakeUsers()));
      await tester.pumpWidget(
        app(const QuestionStatsView(questionId: 1, correctKeys: ['A'])),
      );
      await tester.pumpAndSettle();

      expect(find.text('0 · Rất kém'), findsOneWidget);
      final shaky = find.text('2 · Trung bình');
      expect(shaky, findsOneWidget);
      final text = tester.renderObject<RenderParagraph>(shaky);
      expect(text.didExceedMaxLines, isFalse);
    });

    testWidgets('thống kê: hiện tên người đánh giá, lỗi thì hiện id', (
      tester,
    ) async {
      getIt.registerSingleton<QuestionBankRepository>(
        _FakeBank(const [])
          ..ratingItems = const [
            RatingItem(userId: 5, rating: 4, comment: 'Hay'),
            RatingItem(userId: 6, rating: 3),
          ],
      );
      getIt.registerSingleton<UserDirectory>(UserDirectory(_FakeUsers()));
      // Đủ cao để thấy danh sách nhận xét dưới phần thống kê
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(const QuestionStatsView(questionId: 1)));
      await tester.pumpAndSettle();

      expect(find.text('Trần Thị B'), findsOneWidget);
      expect(find.text('Người dùng #5'), findsNothing);
      expect(find.text('Người dùng #6'), findsOneWidget);
    });

    for (final (role, visible) in [
      (UserRole.student, true),
      (UserRole.lecturer, false),
    ]) {
      testWidgets('luyện tập: nguồn câu hỏi ${visible ? 'hiện' : 'ẩn'} với '
          '${role.name}', (tester) async {
        getIt.registerSingleton<QuestionBankRepository>(
          _FakeBank([_practice(1, source: QuestionSource.llm)]),
        );
        await tester.pumpWidget(
          app(const PracticeView(sessionId: 7), role: role),
        );
        await tester.pumpAndSettle();
        expect(find.text('AI sinh'), visible ? findsOneWidget : findsNothing);
      });
    }

    group('form: import từ file .txt', () {
      final original = pickTextFile;
      tearDown(() => pickTextFile = original);

      void fakeFile(String name, String text) =>
          pickTextFile = () async =>
              (name: name, bytes: Uint8List.fromList(utf8.encode(text)));

      Future<void> tapImport(WidgetTester tester) async {
        await tester.pumpWidget(app(const SubmissionFormView()));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Import từ file .txt'));
        await tester.pumpAndSettle();
      }

      testWidgets('thành công: báo số câu rồi mở màn duyệt', (tester) async {
        fakeFile(
          'de.txt',
          'Câu một?\nA. a\nB. b\nANSWER: B\n\nCâu hai?\nA. x\nB. y\nANSWER: A',
        );
        await tapImport(tester);

        expect(find.text('Tải file thành công: 2 câu'), findsOneWidget);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(find.text('Duyệt câu import'), findsOneWidget);
        expect(find.text('Đã xử lý 0/2'), findsOneWidget);
        expect(find.text('Câu một?'), findsOneWidget);
        expect(submissions.proposed, isEmpty);
      });

      testWidgets('lỗi: file không phải .txt thì báo, không crash', (
        tester,
      ) async {
        fakeFile('de.pdf', 'x');
        await tapImport(tester);
        expect(find.text('Tải file thất bại'), findsOneWidget);
        expect(find.textContaining('Hãy chọn file .txt'), findsOneWidget);
      });

      testWidgets('một câu sai thì không mở màn duyệt', (tester) async {
        fakeFile(
          'de.txt',
          'Đúng?\nA. a\nB. b\nANSWER: A\n\nSai?\nA. a\nB. b\n',
        );
        await tapImport(tester);
        expect(find.text('Tải file thất bại'), findsOneWidget);
        expect(find.textContaining('1 câu sai định dạng'), findsOneWidget);
        expect(find.textContaining('thiếu dòng ANSWER'), findsOneWidget);
        expect(find.text('Duyệt câu import'), findsNothing);
      });

      testWidgets('câu soạn dở thì báo ngay, không mở hộp chọn file', (
        tester,
      ) async {
        var opened = false;
        pickTextFile = () async {
          opened = true;
          return null;
        };
        await tester.pumpWidget(app(const SubmissionFormView()));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).at(3), 'Câu dở dang?');
        await tester.tap(find.byTooltip('Import từ file .txt'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.textContaining('sửa trước khi import'), findsOneWidget);
        expect(opened, isFalse);
        await tester.pumpAndSettle(const Duration(seconds: 5));
      });

      testWidgets('lỗi: quá 50 câu thì báo rõ', (tester) async {
        fakeFile(
          'de.txt',
          [
            for (var i = 0; i < 51; i++) 'Câu $i?\nA. a\nB. b\nANSWER: A\n',
          ].join('\n'),
        );
        await tapImport(tester);
        expect(find.textContaining('File có 51 câu hợp lệ'), findsOneWidget);
        expect(find.textContaining('50 câu/phiên'), findsOneWidget);
      });
    });

    group('duyệt câu import', () {
      final five = [
        for (var i = 1; i <= 5; i++)
          ParsedQuestion(
            content: 'Câu số $i?',
            options: ['Đúng $i', 'Sai $i'],
            correctIndex: 0,
            line: i,
          ),
      ];

      Future<void> open(WidgetTester tester, {String title = 'Ôn tập'}) async {
        tester.view.physicalSize = const Size(900, 3000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          app(
            BlocProvider(
              create: (_) =>
                  SubmissionFormCubit(submissions, _FakeSubjects())
                    ..loadClasses(),
              child: ImportReviewView(
                questions: five,
                courseClassId: 100,
                title: title,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tapText(WidgetTester tester, String text) async {
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      bool sendEnabled(WidgetTester tester) =>
          tester
              .widget<AppButton>(find.widgetWithText(AppButton, 'Gửi đề xuất'))
              .onPressed !=
          null;

      testWidgets('còn câu chưa duyệt thì không gửi được, có lý do', (
        tester,
      ) async {
        await open(tester);
        expect(find.text('Đã xử lý 0/5'), findsOneWidget);
        expect(find.text('Còn 5 câu chưa duyệt.'), findsOneWidget);
        expect(sendEnabled(tester), isFalse);

        await tapText(tester, 'Duyệt');
        expect(find.text('Đã xử lý 1/5'), findsOneWidget);
        expect(find.text('Còn 4 câu chưa duyệt.'), findsOneWidget);
        expect(sendEnabled(tester), isFalse);
        expect(submissions.proposed, isEmpty);
      });

      testWidgets('thiếu tiêu đề thì không gửi được', (tester) async {
        await open(tester, title: '');
        for (var i = 0; i < 5; i++) {
          await tapText(tester, 'Duyệt');
        }
        expect(find.text('Chưa nhập tiêu đề phiên.'), findsOneWidget);
        expect(sendEnabled(tester), isFalse);
      });

      testWidgets('import 5 câu, sửa 1, bỏ 1, gửi: phiên có đúng 4 câu', (
        tester,
      ) async {
        await open(tester);

        await tapText(tester, 'Duyệt'); // câu 1
        await tapText(tester, 'Sửa'); // câu 2
        await tester.enterText(
          find.widgetWithText(TextField, 'Câu số 2?'),
          'Câu số 2 đã sửa?',
        );
        await tapText(tester, 'Lưu & duyệt');
        await tapText(tester, 'Bỏ'); // câu 3
        expect(find.text('Đã xử lý 3/5'), findsOneWidget);
        await tapText(tester, 'Duyệt'); // câu 4
        await tapText(tester, 'Duyệt'); // câu 5

        expect(find.text('Đã xử lý 5/5'), findsOneWidget);
        expect(sendEnabled(tester), isTrue);
        await tapText(tester, 'Gửi đề xuất');

        final sent = submissions.proposed.single;
        expect(sent.courseClassId, 100);
        expect(sent.title, 'Ôn tập');
        expect(
          [for (final q in sent.questions) q.content],
          ['Câu số 1?', 'Câu số 2 đã sửa?', 'Câu số 4?', 'Câu số 5?'],
        );
      });

      testWidgets('chọn chủ đề của môn thì gửi topic_id', (tester) async {
        await open(tester);
        await tester.ensureVisible(find.text('Không chọn'));
        await tester.pumpAndSettle();
        await tapText(tester, 'Không chọn');
        await tester.tap(find.text('Cây nhị phân').last);
        await tester.pumpAndSettle();
        for (var i = 0; i < 5; i++) {
          await tapText(tester, 'Duyệt');
        }
        await tapText(tester, 'Gửi đề xuất');

        final sent = submissions.proposed.single.questions;
        expect(sent.first.toProposeJson()['topic_id'], 7);
        expect(sent.last.toProposeJson().containsKey('topic_id'), isFalse);
      });

      testWidgets('nhảy tới câu chưa duyệt', (tester) async {
        await open(tester);
        await tapText(tester, 'Duyệt'); // tới câu 2
        await tester.tap(find.bySemanticsLabel('Câu 1: Đã duyệt'));
        await tester.pumpAndSettle();
        expect(find.text('1/5'), findsOneWidget);
        await tapText(tester, 'Tới câu chưa duyệt');
        expect(find.text('2/5'), findsOneWidget);
      });

      testWidgets('thoát giữa chừng phải xác nhận', (tester) async {
        await open(tester);
        final nav = tester.state<NavigatorState>(find.byType(Navigator));
        nav.maybePop();
        await tester.pumpAndSettle();
        expect(find.text('Thoát duyệt câu import?'), findsOneWidget);
      });
    });

    testWidgets('form: báo cho sinh viên giảng viên không thấy nguồn', (
      tester,
    ) async {
      await tester.pumpWidget(app(const SubmissionFormView()));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Giảng viên không thấy nguồn này'),
        findsOneWidget,
      );
    });

    testWidgets('chi tiết phiên: thích và bình luận từng câu hỏi', (
      tester,
    ) async {
      final reactions = _FakeReactions();
      final comments = _FakeComments();
      getIt.registerSingleton<ReactionRepository>(reactions);
      getIt.registerSingleton<CommentRepository>(comments);
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(app(const SubmissionDetailView(sessionId: 3)));
      await tester.pumpAndSettle();
      expect(find.text('2 lượt thích'), findsOneWidget);
      expect(find.text('1 bình luận'), findsOneWidget);

      await tester.tap(find.text('Thích'));
      await tester.pumpAndSettle();
      expect(reactions.toggled.single, (TargetType.question, 301));
      expect(find.text('3 lượt thích'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Bình luận'));
      await tester.pumpAndSettle();
      expect(comments.listed.single, (TargetType.question, 301));
      expect(find.text('Chưa có bình luận'), findsOneWidget);
    });

    for (final (role, visible) in [
      (UserRole.student, false),
      (UserRole.lecturer, true),
    ]) {
      testWidgets('chi tiết phiên chờ duyệt: nút AI ${visible ? 'hiện' : 'ẩn'} '
          'với ${role.name}', (tester) async {
        submissions.status = SessionStatus.pending;
        await tester.pumpWidget(
          app(const SubmissionDetailView(sessionId: 3), role: role),
        );
        await tester.pumpAndSettle();
        expect(find.text('AI gợi ý'), visible ? findsOneWidget : findsNothing);
      });
    }

    testWidgets('luyện tập: chọn, nộp rồi thấy kết quả và lời giải', (
      tester,
    ) async {
      getIt.registerSingleton<QuestionBankRepository>(
        _FakeBank([_practice(1)]),
      );
      await tester.pumpWidget(app(const PracticeView(sessionId: 7)));
      await tester.pumpAndSettle();

      expect(find.text('Câu 1/1'), findsOneWidget);
      await tester.tap(find.text('Đúng'));
      await tester.pump();
      await tester.tap(find.text('Nộp đáp án'));
      await tester.pumpAndSettle();

      expect(find.text('Chính xác!'), findsOneWidget);
      expect(find.text('Vì A đúng.'), findsOneWidget);
      expect(find.text('Đánh giá'), findsOneWidget);
    });

    testWidgets('luyện tập: có nút Thích và Bình luận cho từng câu', (
      tester,
    ) async {
      getIt.registerSingleton<ReactionRepository>(_FakeReactions());
      getIt.registerSingleton<CommentRepository>(_FakeComments());
      getIt.registerSingleton<QuestionBankRepository>(
        _FakeBank([_practice(1)]),
      );
      await tester.pumpWidget(app(const PracticeView(sessionId: 7)));
      await tester.pumpAndSettle();

      expect(find.text('Thích'), findsOneWidget);
      expect(find.text('Bình luận'), findsOneWidget);
    });

    group('báo lỗi câu hỏi', () {
      setUp(() {
        getIt.registerSingleton<ReactionRepository>(_FakeReactions());
        getIt.registerSingleton<CommentRepository>(_FakeComments());
      });

      testWidgets('hộp đánh giá không còn lựa chọn báo lỗi', (tester) async {
        await tester.pumpWidget(
          app(
            Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showRatingSheet(context),
                  child: const Text('mở'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('mở'));
        await tester.pumpAndSettle();
        expect(find.text('Đánh giá câu hỏi'), findsOneWidget);
        expect(find.byType(Switch), findsNothing);
        expect(find.text('Gửi báo lỗi'), findsNothing);
      });

      testWidgets('sinh viên: gửi báo lỗi, hiện "Đã báo lỗi", gửi lại để sửa', (
        tester,
      ) async {
        final bank = _FakeBank([_practice(1, answered: true)]);
        getIt.registerSingleton<QuestionBankRepository>(bank);
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(app(const PracticeView(sessionId: 7)));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Báo lỗi câu hỏi'));
        await tester.pumpAndSettle();
        // Bắt buộc nhập mô tả
        final send = find.widgetWithText(AppButton, 'Gửi báo lỗi');
        expect(tester.widget<AppButton>(send).onPressed, isNull);
        await tester.enterText(find.byType(TextField), '  Đáp án B mới đúng ');
        await tester.pump();
        await tester.tap(send);
        await tester.pumpAndSettle();

        expect(bank.reports, [(1, 'Đáp án B mới đúng')]);
        expect(find.text('Đã báo lỗi · Sửa'), findsOneWidget);

        // Mở lại: điền sẵn mô tả cũ, nút là cập nhật
        await tester.tap(find.text('Đã báo lỗi · Sửa'));
        await tester.pumpAndSettle();
        expect(find.text('Đáp án B mới đúng'), findsOneWidget);
        expect(find.text('Cập nhật báo lỗi'), findsOneWidget);
      });

      testWidgets('server báo đã báo lỗi (reported) thì hiện "Đã báo lỗi"', (
        tester,
      ) async {
        getIt.registerSingleton<QuestionBankRepository>(
          _FakeBank([
            PracticeQuestion.fromJson({
              'question_id': 1,
              'content': 'Câu 1',
              'options': [
                {'key': 'A', 'text': 'Đúng'},
              ],
              'my_interaction': {'answered': true, 'reported': true},
            }),
          ]),
        );
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(app(const PracticeView(sessionId: 7)));
        await tester.pumpAndSettle();
        expect(find.text('Đã báo lỗi · Sửa'), findsOneWidget);
        await tester.tap(find.text('Đã báo lỗi · Sửa'));
        await tester.pumpAndSettle();
        expect(find.text('Cập nhật báo lỗi'), findsOneWidget);
      });

      testWidgets('server cho biết report_description thì điền sẵn khi sửa', (
        tester,
      ) async {
        getIt.registerSingleton<QuestionBankRepository>(
          _FakeBank([
            PracticeQuestion.fromJson({
              'question_id': 1,
              'content': 'Câu 1',
              'options': [
                {'key': 'A', 'text': 'Đúng'},
              ],
              'my_interaction': {
                'answered': true,
                'reported': true,
                'report_description': 'Đáp án B mới đúng',
              },
            }),
          ]),
        );
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(app(const PracticeView(sessionId: 7)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Đã báo lỗi · Sửa'));
        await tester.pumpAndSettle();
        expect(find.text('Đáp án B mới đúng'), findsOneWidget);
      });

      testWidgets('can_report = false thì không hiện nút báo lỗi', (
        tester,
      ) async {
        getIt.registerSingleton<QuestionBankRepository>(
          _FakeBank([
            PracticeQuestion.fromJson({
              'question_id': 1,
              'content': 'Câu 1',
              'options': [
                {'key': 'A', 'text': 'Đúng'},
              ],
              'my_interaction': {'answered': true, 'can_report': false},
            }),
          ]),
        );
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(app(const PracticeView(sessionId: 7)));
        await tester.pumpAndSettle();
        expect(find.text('Báo lỗi câu hỏi'), findsNothing);
        expect(find.text('Đã báo lỗi · Sửa'), findsNothing);
      });

      testWidgets('câu chưa duyệt: 403 báo rõ ràng, không đánh dấu đã báo', (
        tester,
      ) async {
        final bank = _FakeBank([_practice(1, answered: true)])
          ..reportError = const ApiException(
            type: ApiErrorType.forbidden,
            statusCode: 403,
            message: 'Forbidden',
          );
        getIt.registerSingleton<QuestionBankRepository>(bank);
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(app(const PracticeView(sessionId: 7)));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Báo lỗi câu hỏi'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Sai đề');
        await tester.pump();
        await tester.tap(find.text('Gửi báo lỗi'));
        await tester.pumpAndSettle();

        expect(
          find.text('Chỉ báo lỗi được câu hỏi thuộc phiên đã duyệt.'),
          findsOneWidget,
        );
        expect(find.text('Báo lỗi câu hỏi'), findsOneWidget);
      });

      testWidgets('giảng viên: luyện tập có lối vào "Báo lỗi của câu hỏi"', (
        tester,
      ) async {
        getIt.registerSingleton<QuestionBankRepository>(
          _FakeBank([_practice(1, answered: true)]),
        );
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          app(const PracticeView(sessionId: 7), role: UserRole.lecturer),
        );
        await tester.pumpAndSettle();
        expect(find.text('Báo lỗi của câu hỏi'), findsOneWidget);
        expect(find.text('Báo lỗi câu hỏi'), findsNothing);
      });

      testWidgets('giảng viên: xem phiếu báo lỗi, xác nhận kèm ghi chú', (
        tester,
      ) async {
        final bank = _FakeBank(const [])
          ..tickets = const [
            ErrorReportTicket(reportKey: 'k1', description: 'Thiếu dữ kiện'),
          ];
        getIt.registerSingleton<QuestionBankRepository>(bank);
        await tester.pumpWidget(
          app(
            const QuestionReportsView(questionId: 9),
            role: UserRole.lecturer,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Thiếu dữ kiện'), findsOneWidget);
        expect(find.text('Nội dung câu bị báo'), findsOneWidget);
        expect(find.text('Phương án sai'), findsOneWidget);
        expect(find.text('Phương án đúng'), findsOneWidget);
        expect(find.text('Vì B đúng'), findsOneWidget);
        expect(find.text('Lập trình di động · Lớp 171149'), findsOneWidget);
        expect(find.text('Nội dung câu bị báo'), findsOneWidget);
        expect(find.text('Phương án sai'), findsOneWidget);
        expect(find.text('Phương án đúng'), findsOneWidget);
        expect(find.text('Vì B đúng'), findsOneWidget);
        expect(find.text('Lập trình di động · Lớp 171149'), findsOneWidget);

        await tester.tap(find.widgetWithText(AppButton, 'Xác nhận lỗi'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), ' Đúng là thiếu ');
        await tester.tap(find.widgetWithText(AppButton, 'Xác nhận lỗi').last);
        await tester.pumpAndSettle();

        expect(bank.ticketReviews, [(9, 'k1', true, 'Đúng là thiếu')]);
        expect(find.text('Đã xác nhận lỗi'), findsOneWidget);
      });

      testWidgets('giảng viên: từ chối báo lỗi', (tester) async {
        final bank = _FakeBank(const [])
          ..tickets = const [
            ErrorReportTicket(reportKey: 'k2', description: 'Sai'),
          ];
        getIt.registerSingleton<QuestionBankRepository>(bank);
        await tester.pumpWidget(
          app(
            const QuestionReportsView(questionId: 9),
            role: UserRole.lecturer,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(AppButton, 'Từ chối'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(AppButton, 'Từ chối').last);
        await tester.pumpAndSettle();

        expect(bank.ticketReviews, [(9, 'k2', false, '')]);
        expect(find.text('Đã từ chối'), findsOneWidget);
      });

      testWidgets('giảng viên: phiếu đã xét hiện trạng thái, không còn nút', (
        tester,
      ) async {
        final bank = _FakeBank(const [])
          ..tickets = const [
            ErrorReportTicket(
              reportKey: 'k3',
              description: 'Đáp án sai',
              status: ErrorReportStatus.confirmed,
              reviewNote: 'Đã sửa',
            ),
          ];
        getIt.registerSingleton<QuestionBankRepository>(bank);
        await tester.pumpWidget(
          app(
            const QuestionReportsView(questionId: 9),
            role: UserRole.lecturer,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Đã xác nhận lỗi'), findsOneWidget);
        expect(find.text('Ghi chú: Đã sửa'), findsOneWidget);
        expect(find.widgetWithText(AppButton, 'Từ chối'), findsNothing);
      });
    });

    testWidgets('thích: nhớ trên máy, mở lại màn vẫn hiện đã thích', (
      tester,
    ) async {
      final reactions = _FakeReactions();
      getIt.registerSingleton<ReactionRepository>(reactions);
      getIt.registerSingleton<CommentRepository>(_FakeComments());
      getIt.registerSingleton<QuestionBankRepository>(
        _FakeBank([_practice(1)]),
      );
      await tester.pumpWidget(app(const PracticeView(sessionId: 7)));
      await tester.pumpAndSettle();
      expect(find.byIcon(AppIcons.likeFill), findsNothing);

      await tester.tap(find.text('Thích'));
      await tester.pumpAndSettle();
      expect(find.byIcon(AppIcons.likeFill), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(const PracticeView(sessionId: 7)));
      await tester.pumpAndSettle();
      expect(find.byIcon(AppIcons.likeFill), findsOneWidget);
    });
  });
}
