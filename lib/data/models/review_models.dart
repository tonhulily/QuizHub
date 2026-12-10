import 'package:equatable/equatable.dart';

import '../../core/utils/json_utils.dart';
import 'cursor_page.dart';
import 'question_models.dart';
import 'session_models.dart';

enum RejectionCode {
  duplicate('DUPLICATE', 'Trùng với câu khác'),
  incorrectAnswer('INCORRECT_ANSWER', 'Đáp án sai'),
  ambiguous('AMBIGUOUS_OR_INCOMPLETE', 'Mơ hồ hoặc thiếu thông tin'),
  outOfScope('OUT_OF_SCOPE', 'Ngoài phạm vi môn học'),
  lowQuality('LOW_QUALITY', 'Chất lượng thấp'),
  other('OTHER', 'Lý do khác'),
  unspecified('UNSPECIFIED', 'Chưa nêu lý do'),
  autoRejected('AUTO_REJECTED_ON_COMPLETION', 'Tự từ chối khi chốt phiên');

  final String apiValue;
  final String label;
  const RejectionCode(this.apiValue, this.label);

  static const choices = [
    duplicate,
    incorrectAnswer,
    ambiguous,
    outOfScope,
    lowQuality,
    other,
  ];

  static RejectionCode? parse(dynamic v) {
    final s = J.stringOr(v).toUpperCase();
    for (final c in values) {
      if (c.apiValue == s) return c;
    }
    return null;
  }
}

class ReviewSession extends Equatable {
  final int sessionId;
  final String title;
  final String? content;
  final String? subjectCode;
  final String? subjectName;
  final String? classCode;
  final String? semesterName;
  final String? authorName;
  final String? authorAvatarUrl;
  final SessionStatus status;
  final DateTime? createdAt;

  const ReviewSession({
    required this.sessionId,
    required this.title,
    this.content,
    this.subjectCode,
    this.subjectName,
    this.classCode,
    this.semesterName,
    this.authorName,
    this.authorAvatarUrl,
    this.status = SessionStatus.unknown,
    this.createdAt,
  });

  factory ReviewSession.fromJson(Map<String, dynamic> json) {
    final author = J.asMap(json['author']);
    return ReviewSession(
      sessionId: J.intOr(json['session_id']),
      title: J.stringOr(json['title'], 'Phiên đề xuất'),
      content: J.asString(json['content']),
      subjectCode: J.asString(json['subject_code']),
      subjectName: J.asString(json['topic'] ?? json['subject_name']),
      classCode: J.asString(json['class_code']),
      semesterName: J.asString(json['semester_name']),
      authorName: J.asString(author?['full_name']),
      authorAvatarUrl: J.asString(author?['avatar_url']),
      status: SessionStatus.parse(json['status']),
      createdAt: J.asDate(json['created_at']),
    );
  }

  static CursorPage<ReviewSession> pageFromJson(dynamic data) =>
      CursorPage.fromJson(data, ReviewSession.fromJson);

  @override
  List<Object?> get props => [sessionId, title, status, classCode];
}

class DuplicateWarning extends Equatable {
  final int questionId;
  final int similarQuestionId;
  final String scope;
  final double? similarity;
  final String? snippet;

  const DuplicateWarning({
    required this.questionId,
    required this.similarQuestionId,
    this.scope = '',
    this.similarity,
    this.snippet,
  });

  bool get sameSession => scope.toUpperCase() == 'SAME_SESSION';

  factory DuplicateWarning.fromJson(Map<String, dynamic> json) =>
      DuplicateWarning(
        questionId: J.intOr(json['question_id']),
        similarQuestionId: J.intOr(json['similar_question_id']),
        scope: J.stringOr(json['scope']),
        similarity: J.asDouble(json['similarity_score']),
        snippet: J.asString(json['matched_snippet']),
      );

  @override
  List<Object?> get props => [questionId, similarQuestionId, scope];
}

class ReviewQuestion extends Equatable {
  final int questionId;
  final String content;
  final List<String> imageUrls;
  final List<QuestionOption> options;
  final String? correctAnswer;
  final String? explanation;
  final Difficulty difficulty;
  final QuestionStatus status;
  final RejectionCode? rejectionCode;
  final String? rejectionReason;
  final List<DuplicateWarning> duplicates;

  const ReviewQuestion({
    required this.questionId,
    required this.content,
    this.imageUrls = const [],
    this.options = const [],
    this.correctAnswer,
    this.explanation,
    this.difficulty = Difficulty.unclassified,
    this.status = QuestionStatus.pending,
    this.rejectionCode,
    this.rejectionReason,
    this.duplicates = const [],
  });

  factory ReviewQuestion.fromJson(
    Map<String, dynamic> json, {
    List<DuplicateWarning> duplicates = const [],
  }) => ReviewQuestion(
    questionId: J.intOr(json['question_id']),
    content: J.stringOr(json['content']),
    imageUrls: jsonStrings(json['image_urls']),
    options: J.list(json['options'], QuestionOption.fromJson),
    correctAnswer: J.asString(json['correct_answer']),
    explanation: J.asString(json['explanation']),
    difficulty: Difficulty.parse(json['difficulty']),
    status: QuestionStatus.parse(json['status']),
    rejectionCode: RejectionCode.parse(json['rejection_code']),
    rejectionReason: J.asString(json['rejection_reason']),
    duplicates: duplicates,
  );

  @override
  List<Object?> get props => [questionId, status, rejectionCode, duplicates];
}

class ReviewDetail extends Equatable {
  final SessionStatus status;
  final List<ReviewQuestion> questions;

  const ReviewDetail({
    this.status = SessionStatus.unknown,
    this.questions = const [],
  });
  bool get readOnly => status == SessionStatus.resolved;
  int count(QuestionStatus s) => questions.where((q) => q.status == s).length;

  List<int> get pendingIds => [
    for (final q in questions)
      if (q.status == QuestionStatus.pending) q.questionId,
  ];

  factory ReviewDetail.fromJson(Map<String, dynamic> json) {
    final warnings = J.list(
      json['duplicate_warnings'],
      DuplicateWarning.fromJson,
    );
    return ReviewDetail(
      status: SessionStatus.parse(json['session_status']),
      questions: [
        for (final m in J.asList(json['items']))
          if (J.asMap(m) case final map?)
            ReviewQuestion.fromJson(
              map,
              duplicates: [
                for (final w in warnings)
                  if (w.questionId == J.intOr(map['question_id'])) w,
              ],
            ),
      ],
    );
  }

  @override
  List<Object?> get props => [status, questions];
}
