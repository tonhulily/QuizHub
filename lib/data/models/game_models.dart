import 'package:equatable/equatable.dart';

import '../../core/utils/json_utils.dart';
import 'cursor_page.dart';
import 'question_models.dart';

/// Loại minigame (`game_type` của `GamePredictionResponse`).
///
/// App hiện cho chơi Game 1, 2, 4 (Swagger mục 21); các loại khác vẫn parse
/// được để lịch sử dự đoán không hiện sai.
enum GameType {
  participants('GAME_1_PARTICIPANTS', 'Đoán số người đề xuất', 1),
  approvedQuestions('GAME_2_APPROVED_QUESTIONS', 'Đoán số câu được duyệt', 2),
  authorConfidence('GAME_3_AUTHOR_CONFIDENCE', 'Đoán mức độ yêu thích', 3),
  bankSize('GAME_4_SUBJECT_BANK_SIZE', 'Đoán quy mô ngân hàng đề', 4),
  reportError('GAME_5_REPORT_ERROR', 'Báo câu lỗi', 5),
  llmIdentification('GAME_6_LLM_IDENTIFICATION', 'Đoán câu do AI tạo', 6),
  unknown('', 'Minigame', 0);

  final String apiValue;
  final String label;
  final int number;
  const GameType(this.apiValue, this.label, this.number);

  /// "Minigame 1 · Đoán số người đề xuất"
  String get title => number == 0 ? label : 'Minigame $number · $label';

  static GameType parse(dynamic v) {
    final s = J.stringOr(v).toUpperCase();
    for (final x in values) {
      if (x != unknown && x.apiValue == s) return x;
    }
    return unknown;
  }
}

/// Một lượt dự đoán (`GamePredictionResponse`) - kết quả của các API đặt
/// cược và từng phần tử của `GET /games/my-predictions`.
class GamePrediction extends Equatable {
  final int predictionId;
  final GameType gameType;

  /// `COURSE_CLASS` | `SESSION` | `SUBJECT` | `GAME6_SESSION`
  final String? targetType;
  final int? targetId;
  final Map<String, dynamic> predictionData;
  final Map<String, dynamic> actualData;

  /// false khi server còn `PENDING` (chưa tổng kết).
  final bool resolved;

  /// Chỉ có nghĩa khi [resolved].
  final bool isCorrect;
  final DateTime? createdAt;
  final DateTime? resolvedAt;

  const GamePrediction({
    required this.predictionId,
    this.gameType = GameType.unknown,
    this.targetType,
    this.targetId,
    this.predictionData = const {},
    this.actualData = const {},
    this.resolved = false,
    this.isCorrect = false,
    this.createdAt,
    this.resolvedAt,
  });

  factory GamePrediction.fromJson(Map<String, dynamic> json) => GamePrediction(
    predictionId: J.intOr(json['prediction_id']),
    gameType: GameType.parse(json['game_type']),
    targetType: J.asString(json['target_type']),
    targetId: J.asInt(json['target_id']),
    predictionData: J.asMap(json['prediction_data']) ?? const {},
    actualData: J.asMap(json['actual_data']) ?? const {},
    resolved: J.stringOr(json['status']).toUpperCase() == 'RESOLVED',
    isCorrect: J.asBool(json['is_correct']),
    createdAt: J.asDate(json['created_at']),
    resolvedAt: J.asDate(json['resolved_at']),
  );

  static CursorPage<GamePrediction> pageFromJson(dynamic data) {
    final map = J.asMap(data);
    final key = map != null && map['contents'] is List ? 'contents' : 'items';
    return CursorPage.fromJson(data, GamePrediction.fromJson, itemsKey: key);
  }

  /// Kết quả Minigame 3 (null nếu không phải Game 3).
  Game3Result? get game3 => gameType == GameType.authorConfidence
      ? Game3Result.fromData(predictionData, actualData)
      : null;

  /// Câu đã báo lỗi + kết quả thẩm định (null nếu không phải Game 5).
  Game5Result? get game5 => gameType == GameType.reportError
      ? Game5Result.fromData(
          predictionData,
          actualData,
          resolved: resolved,
          isCorrect: isCorrect,
        )
      : null;

  /// Số câu đã chọn + kết quả (null nếu không phải Game 6).
  Game6Result? get game6 => gameType == GameType.llmIdentification
      ? Game6Result.fromData(predictionData, actualData)
      : null;

  /// Mô tả ngắn điều đã đoán, vd "Đoán 12 người".
  String get predictionText =>
      _describe(predictionData) ??
      (isReport ? 'Đã báo lỗi câu hỏi' : 'Đã đặt dự đoán');

  /// Mô tả kết quả thực tế (null khi chưa tổng kết / server không gửi).
  String? get actualText => resolved ? _describe(actualData) : null;

  List<int> get selectedLlmQuestionIds => [
    for (final id in J.asList(_value(predictionData, _selectedKey)))
      ?J.asInt(id),
  ];

  static const _selectedKey = 'selected_llm_question_ids';
  static dynamic _value(Map<String, dynamic> d, String key) =>
      d[key] ??
      d[key.replaceAllMapped(RegExp(r'_([a-z])'), (m) => m[1]!.toUpperCase())];

  /// Game 5: lượt báo lỗi câu hỏi (không phải dự đoán). "Trúng" nghĩa là
  /// giảng viên xác nhận lỗi.
  bool get isReport => gameType == GameType.reportError;

  /// Game 5: câu bị báo lỗi (`target_id` hoặc trong `prediction_data`).
  int? get reportedQuestionId =>
      J.asInt(_value(predictionData, 'question_id')) ??
      (targetType == null || targetType == 'QUESTION' ? targetId : null);

  /// Đọc số liệu theo từng loại game. Server không chốt tên khoá trong
  /// Swagger (`object`) nên thử cả tên trong request lẫn tên rút gọn.
  String? _describe(Map<String, dynamic> d) {
    if (d.isEmpty) return null;
    int? pick(List<String> keys) {
      for (final k in keys) {
        if (J.asInt(_value(d, k)) case final v?) return v;
      }
      return null;
    }

    switch (gameType) {
      case GameType.participants:
        final n = pick(['predicted_count', 'actual_count', 'count']);
        return n == null ? null : '$n người đề xuất';
      case GameType.approvedQuestions:
        final llm = pick([
          'predicted_llm_count',
          'actual_llm_count',
          'llm_count',
          'llm',
        ]);
        final human = pick([
          'predicted_human_count',
          'actual_human_count',
          'human_count',
          'human',
        ]);
        if (llm == null && human == null) return null;
        return '${llm ?? 0} câu AI · ${human ?? 0} câu tự soạn';
      case GameType.authorConfidence:
        final n = J
            .asList(
              _pick(d, const ['questions', 'question_ids', 'items', 'details']),
            )
            .length;
        return n == 0 ? null : '$n câu';
      case GameType.reportError:
        // Server không chốt khoá trong Swagger: thử các tên hay gặp
        for (final k in ['description', 'notes', 'note', 'reason', 'comment']) {
          final t = J.asString(d[k])?.trim();
          if (t != null && t.isNotEmpty) return t;
        }
        return null;
      case GameType.llmIdentification:
        final n = Game6Result.fromData(d, const {}).selectedCount;
        return n == null ? null : 'Chọn $n câu do AI tạo';
      case GameType.bankSize:
        final n = pick([
          'predicted_bank_size',
          'actual_bank_size',
          'bank_size',
          'count',
        ]);
        return n == null ? null : '$n câu hỏi';
      default:
        return null;
    }
  }

  @override
  List<Object?> get props => [
    predictionId,
    gameType,
    targetType,
    targetId,
    predictionData,
    actualData,
    resolved,
    isCorrect,
    createdAt,
    resolvedAt,
  ];
}

/// Giá trị của khoá đầu tiên có trong [d] (khác null / chuỗi rỗng).
/// Backend chỉ ghi `prediction_data` / `actual_data` là "object" nên mỗi
/// trường thử vài tên khoá; thiếu hết thì null và màn hình ẩn dòng đó.
dynamic _pick(Map<String, dynamic> d, List<String> keys) {
  for (final k in keys) {
    final v = GamePrediction._value(d, k);
    if (v != null && v != '') return v;
  }
  return null;
}

/// Như [_pick] nhưng tìm lần lượt trong nhiều map (ưu tiên map đứng trước).
dynamic _pickIn(List<Map<String, dynamic>> maps, List<String> keys) {
  for (final m in maps) {
    if (_pick(m, keys) case final v?) return v;
  }
  return null;
}

/// Kết quả lượt Minigame 3 (`outcome`).
enum Game3Outcome {
  won('Thắng'),
  lost('Thua'),
  insufficientRatings('Chưa đủ đánh giá');

  final String label;
  const Game3Outcome(this.label);

  static Game3Outcome? parse(dynamic v) =>
      switch (J.stringOr(v).toUpperCase()) {
        'WON' || 'WIN' => won,
        'LOST' || 'LOSE' => lost,
        'INSUFFICIENT_RATINGS' || 'INSUFFICIENT' => insufficientRatings,
        _ => null,
      };
}

/// Một câu trong kết quả Minigame 3. Trường nào server không gửi thì null.
class Game3QuestionResult extends Equatable {
  final int? questionId;
  final String? questionCode;

  /// Thứ tự câu trong phiên (từ 1).
  final int? order;

  /// Độ tự tin tác giả đã khai (0 - 4).
  final double? confidence;

  /// Điểm đánh giá trung bình của cộng đồng.
  final double? averageRating;
  final int? ratingCount;

  /// Nhận định (VD: "Khớp", "Không khớp" hoặc lời nhận xét của server).
  final String? verdict;

  /// Độ tự tin khai có khớp đánh giá không.
  final bool? matched;

  const Game3QuestionResult({
    this.questionId,
    this.questionCode,
    this.order,
    this.confidence,
    this.averageRating,
    this.ratingCount,
    this.verdict,
    this.matched,
  });

  factory Game3QuestionResult.fromJson(Map<String, dynamic> j) {
    final matchedRaw = _pick(j, const ['matched', 'is_matched', 'is_match']);
    final verdictRaw = J.asString(
      _pick(j, const [
        'verdict',
        'assessment',
        'evaluation',
        'remark',
        'comment',
        'note',
        'result',
      ]),
    );
    final matched = matchedRaw == null
        ? _matchedFrom(verdictRaw)
        : J.asBool(matchedRaw);
    return Game3QuestionResult(
      questionId: J.asInt(_pick(j, const ['question_id'])),
      questionCode: J.asString(_pick(j, const ['question_code', 'code'])),
      order: J.asInt(
        _pick(j, const ['order', 'question_order', 'order_index', 'position']),
      ),
      confidence: J.asDouble(
        _pick(j, const [
          'confidence',
          'declared_confidence',
          'author_confidence',
          'predicted_confidence',
        ]),
      ),
      averageRating: J.asDouble(
        _pick(j, const [
          'average_rating',
          'avg_rating',
          'average_score',
          'avg_score',
          'rating',
        ]),
      ),
      ratingCount: J.asInt(
        _pick(j, const [
          'rating_count',
          'ratings_count',
          'total_ratings',
          'num_ratings',
        ]),
      ),
      verdict:
          _verdictText(verdictRaw) ??
          (matched == null ? null : (matched ? 'Khớp' : 'Không khớp')),
      matched: matched,
    );
  }

  static bool? _matchedFrom(String? v) => switch (v?.toUpperCase()) {
    'MATCHED' || 'MATCH' => true,
    'UNMATCHED' || 'MISMATCHED' || 'NOT_MATCHED' || 'MISMATCH' => false,
    _ => null,
  };

  static String? _verdictText(String? v) => switch (_matchedFrom(v)) {
    true => 'Khớp',
    false => 'Không khớp',
    null => switch (v?.toUpperCase()) {
      'INSUFFICIENT_RATINGS' => 'Chưa đủ đánh giá',
      _ => v,
    },
  };

  /// Gộp thông tin của cùng một câu từ `prediction_data` (độ tự tin đã khai)
  /// và `actual_data` (điểm, nhận định); [this] được ưu tiên.
  Game3QuestionResult merge(Game3QuestionResult o) => Game3QuestionResult(
    questionId: questionId ?? o.questionId,
    questionCode: questionCode ?? o.questionCode,
    order: order ?? o.order,
    confidence: confidence ?? o.confidence,
    averageRating: averageRating ?? o.averageRating,
    ratingCount: ratingCount ?? o.ratingCount,
    verdict: verdict ?? o.verdict,
    matched: matched ?? o.matched,
  );

  @override
  List<Object?> get props => [
    questionId,
    questionCode,
    order,
    confidence,
    averageRating,
    ratingCount,
    verdict,
    matched,
  ];
}

/// Kết quả Minigame 3: đoán mức độ yêu thích (độ tự tin tác giả khai so với
/// đánh giá cộng đồng).
class Game3Result extends Equatable {
  /// null khi chưa tổng kết hoặc server không gửi.
  final Game3Outcome? outcome;
  final int? matchedCount;
  final int? unmatchedCount;
  final List<Game3QuestionResult> questions;

  const Game3Result({
    this.outcome,
    this.matchedCount,
    this.unmatchedCount,
    this.questions = const [],
  });

  static const _listKeys = [
    'questions',
    'question_results',
    'results',
    'details',
    'items',
  ];

  factory Game3Result.fromData(
    Map<String, dynamic> prediction,
    Map<String, dynamic> actual,
  ) {
    List<Game3QuestionResult> read(Map<String, dynamic> d) =>
        J.list(_pick(d, _listKeys), Game3QuestionResult.fromJson);

    // Gộp theo question_id (hoặc thứ tự) giữa hai map
    final declared = read(prediction);
    final out = <Game3QuestionResult>[];
    for (final a in read(actual)) {
      final i = declared.indexWhere(
        (p) =>
            (a.questionId != null && p.questionId == a.questionId) ||
            (a.questionId == null && a.order != null && p.order == a.order),
      );
      out.add(i < 0 ? a : a.merge(declared.removeAt(i)));
    }
    out.addAll(declared);
    final sorted = [...out]
      ..sort((a, b) => (a.order ?? 1 << 30).compareTo(b.order ?? 1 << 30));

    int? count(List<String> keys, bool want) =>
        J.asInt(_pick(actual, keys)) ??
        (sorted.any((q) => q.matched != null)
            ? sorted.where((q) => q.matched == want).length
            : null);
    return Game3Result(
      outcome: Game3Outcome.parse(
        _pick(actual, const ['outcome', 'result', 'status']),
      ),
      matchedCount: count(const [
        'matched_count',
        'match_count',
        'matched',
        'matched_questions',
      ], true),
      unmatchedCount: count(const [
        'unmatched_count',
        'mismatched_count',
        'not_matched_count',
        'unmatched',
        'mismatched',
      ], false),
      questions: sorted,
    );
  }

  @override
  List<Object?> get props => [outcome, matchedCount, unmatchedCount, questions];
}

/// Trạng thái thẩm định của câu báo lỗi (Minigame 5).
enum Game5Verdict {
  pending('Chờ giảng viên thẩm định'),
  accepted('Được cộng điểm'),
  rejected('Bị từ chối');

  final String label;
  const Game5Verdict(this.label);

  static Game5Verdict? parse(dynamic v) =>
      switch (J.stringOr(v).toUpperCase()) {
        'PENDING' || 'WAITING' || 'IN_REVIEW' => pending,
        'ACCEPTED' ||
        'APPROVED' ||
        'CONFIRMED' ||
        'VALID' ||
        'REWARDED' => accepted,
        'REJECTED' || 'DENIED' || 'INVALID' || 'DISMISSED' => rejected,
        _ => null,
      };
}

/// Minigame 5: câu đã báo lỗi và kết quả thẩm định của giảng viên.
class Game5Result extends Equatable {
  final int? questionId;
  final String? questionCode;

  /// Nội dung câu hỏi (nếu server gửi kèm).
  final String? questionContent;

  /// Lỗi người chơi đã báo.
  final String? reason;
  final Game5Verdict verdict;

  /// Điểm được cộng cho người báo (khi [Game5Verdict.accepted]).
  final double? points;

  /// Ghi chú / lý do của giảng viên.
  final String? lecturerNote;

  const Game5Result({
    this.questionId,
    this.questionCode,
    this.questionContent,
    this.reason,
    this.verdict = Game5Verdict.pending,
    this.points,
    this.lecturerNote,
  });

  factory Game5Result.fromData(
    Map<String, dynamic> prediction,
    Map<String, dynamic> actual, {
    required bool resolved,
    required bool isCorrect,
  }) {
    final both = [prediction, actual];
    final parsed = Game5Verdict.parse(
      _pick(actual, const [
        'verdict',
        'review_status',
        'status',
        'result',
        'outcome',
        'decision',
      ]),
    );
    final verdict = !resolved
        ? Game5Verdict.pending
        : parsed == null || parsed == Game5Verdict.pending
        ? (isCorrect ? Game5Verdict.accepted : Game5Verdict.rejected)
        : parsed;
    return Game5Result(
      questionId: J.asInt(_pickIn(both, const ['question_id'])),
      questionCode: J.asString(_pickIn(both, const ['question_code', 'code'])),
      questionContent: J.asString(
        _pickIn(both, const ['question_content', 'content']),
      ),
      reason: J.asString(
        _pick(prediction, const [
          'reason',
          'description',
          'error_description',
          'error_type',
          'message',
          'note',
          'notes',
        ]),
      ),
      verdict: verdict,
      points: J.asDouble(
        _pick(actual, const [
          'points',
          'reward_points',
          'awarded_points',
          'bonus_points',
          'point',
        ]),
      ),
      lecturerNote: J.asString(
        _pick(actual, const [
          'lecturer_note',
          'reject_reason',
          'rejection_reason',
          'feedback',
          'comment',
          'note',
          'notes',
          'reason',
        ]),
      ),
    );
  }

  @override
  List<Object?> get props => [
    questionId,
    questionCode,
    questionContent,
    reason,
    verdict,
    points,
    lecturerNote,
  ];
}

/// Minigame 6: số câu người chơi chọn là do AI tạo.
class Game6Result extends Equatable {
  final int? selectedCount;

  /// Số câu đoán đúng / tổng số câu (nếu server gửi khi tổng kết).
  final int? correctCount;
  final int? totalCount;

  const Game6Result({this.selectedCount, this.correctCount, this.totalCount});

  factory Game6Result.fromData(
    Map<String, dynamic> prediction,
    Map<String, dynamic> actual,
  ) {
    final ids = _pick(prediction, const [
      'selected_llm_question_ids',
      'selected_question_ids',
      'selected_ids',
    ]);
    return Game6Result(
      selectedCount: ids is List
          ? ids.length
          : J.asInt(
              _pick(prediction, const ['selected_count', 'selected_llm_count']),
            ),
      correctCount: J.asInt(
        _pick(actual, const ['correct_count', 'correct', 'matched_count']),
      ),
      totalCount: J.asInt(
        _pick(actual, const ['total_count', 'total', 'total_questions']),
      ),
    );
  }

  @override
  List<Object?> get props => [selectedCount, correctCount, totalCount];
}

/// Lớp học phần để đặt cược Game 1 (`MyCourseClassPredictionDto`).
class Game1Class extends Equatable {
  final int courseClassId;
  final String classCode;
  final String? semester;
  final int? subjectId;
  final String? subjectName;
  final String? lecturerName;

  /// Đã đặt cược cho NGÀY MAI ở lớp này chưa (mỗi ngày một lần).
  final bool alreadyPredicted;
  final int? predictedCount;

  const Game1Class({
    required this.courseClassId,
    this.classCode = '',
    this.semester,
    this.subjectId,
    this.subjectName,
    this.lecturerName,
    this.alreadyPredicted = false,
    this.predictedCount,
  });

  factory Game1Class.fromJson(Map<String, dynamic> json) => Game1Class(
    courseClassId: J.intOr(json['course_class_id']),
    classCode: J.stringOr(json['class_code']),
    semester: J.asString(json['semester'] ?? json['semester_name']),
    subjectId: J.asInt(json['subject_id']),
    subjectName: J.asString(json['subject_name']),
    lecturerName: J.asString(json['lecturer_name']),
    alreadyPredicted: J.asBool(json['already_predicted']),
    predictedCount: J.asInt(json['predicted_count']),
  );

  Game1Class copyWith({bool? alreadyPredicted, int? predictedCount}) =>
      Game1Class(
        courseClassId: courseClassId,
        classCode: classCode,
        semester: semester,
        subjectId: subjectId,
        subjectName: subjectName,
        lecturerName: lecturerName,
        alreadyPredicted: alreadyPredicted ?? this.alreadyPredicted,
        predictedCount: predictedCount ?? this.predictedCount,
      );

  @override
  List<Object?> get props => [
    courseClassId,
    classCode,
    semester,
    subjectId,
    subjectName,
    lecturerName,
    alreadyPredicted,
    predictedCount,
  ];
}

/// Phạm vi bảng xếp hạng.
enum LeaderboardPeriod {
  semester('SEMESTER', 'Học kỳ'),
  subject('SUBJECT', 'Theo môn');

  final String apiValue;
  final String label;
  const LeaderboardPeriod(this.apiValue, this.label);
}

/// Một dòng của bảng xếp hạng (`LeaderboardEntryDto`).
class LeaderboardEntry extends Equatable {
  final int rank;
  final int userId;
  final String? userCode;
  final String fullName;
  final String? avatarUrl;
  final String? frameUrl;
  final double totalPoints;
  final bool isCurrentUser;

  const LeaderboardEntry({
    required this.rank,
    required this.userId,
    this.userCode,
    this.fullName = '',
    this.avatarUrl,
    this.frameUrl,
    this.totalPoints = 0,
    this.isCurrentUser = false,
  });

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) =>
      LeaderboardEntry(
        rank: J.intOr(json['rank']),
        userId: J.intOr(json['user_id']),
        userCode: J.asString(json['user_code']),
        fullName: J.stringOr(json['full_name'], 'Người dùng'),
        avatarUrl: J.asString(json['avatar_url']),
        frameUrl: J.asString(json['frame_url']),
        totalPoints: J.asDouble(json['total_points']) ?? 0,
        isCurrentUser: J.asBool(json['is_current_user']),
      );

  @override
  List<Object?> get props => [
    rank,
    userId,
    userCode,
    fullName,
    avatarUrl,
    frameUrl,
    totalPoints,
    isCurrentUser,
  ];
}

/// Thứ hạng của chính mình (`MyRankDto`). [rank] = 0 nghĩa là chưa có điểm.
class MyRank extends Equatable {
  final int rank;
  final double totalPoints;
  final double? topPercent;
  final int totalParticipants;
  final String fullName;
  final String? avatarUrl;
  final String? frameUrl;

  const MyRank({
    this.rank = 0,
    this.totalPoints = 0,
    this.topPercent,
    this.totalParticipants = 0,
    this.fullName = '',
    this.avatarUrl,
    this.frameUrl,
  });

  bool get ranked => rank > 0;

  factory MyRank.fromJson(Map<String, dynamic> json) => MyRank(
    rank: J.intOr(json['rank']),
    totalPoints: J.asDouble(json['total_points']) ?? 0,
    topPercent: J.asDouble(json['top_percent']),
    totalParticipants: J.intOr(json['total_participants']),
    fullName: J.stringOr(json['full_name']),
    avatarUrl: J.asString(json['avatar_url']),
    frameUrl: J.asString(json['frame_url']),
  );

  @override
  List<Object?> get props => [
    rank,
    totalPoints,
    topPercent,
    totalParticipants,
    fullName,
    avatarUrl,
    frameUrl,
  ];
}

/// `GET /games/leaderboard`
class Leaderboard extends Equatable {
  final List<LeaderboardEntry> entries;
  final MyRank? myRank;

  const Leaderboard({this.entries = const [], this.myRank});

  factory Leaderboard.fromJson(Map<String, dynamic> json) => Leaderboard(
    entries: J.list(json['entries'], LeaderboardEntry.fromJson),
    myRank: switch (J.asMap(json['my_rank'])) {
      final m? => MyRank.fromJson(m),
      null => null,
    },
  );

  @override
  List<Object?> get props => [entries, myRank];
}

/// Điểm hiển thị gọn: 12.0 -> "12", 12.25 -> "12.25".
String formatPoints(double v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
}

class Game6Question extends Equatable {
  final int questionId;
  final String content;
  final List<QuestionOption> options;
  final String? explanation;
  final List<String> imageUrls;

  const Game6Question({
    required this.questionId,
    this.content = '',
    this.options = const [],
    this.explanation,
    this.imageUrls = const [],
  });

  factory Game6Question.fromJson(Map<String, dynamic> json) => Game6Question(
    questionId: J.intOr(json['question_id'] ?? json['id']),
    content: J.stringOr(json['content']),
    options: J.list(json['options'], QuestionOption.fromJson),
    explanation: J.asString(json['explanation']),
    imageUrls: [for (final u in J.asList(json['image_urls'])) ?J.asString(u)],
  );

  @override
  List<Object?> get props => [
    questionId,
    content,
    options,
    explanation,
    imageUrls,
  ];
}

class Game6Session extends Equatable {
  final int sessionId;
  final int? weekNumber;
  final int? year;
  final DateTime? startTime;
  final DateTime? endTime;
  final List<Game6Question> questions;

  const Game6Session({
    required this.sessionId,
    this.weekNumber,
    this.year,
    this.startTime,
    this.endTime,
    this.questions = const [],
  });

  factory Game6Session.fromJson(Map<String, dynamic> json) => Game6Session(
    sessionId: J.intOr(json['session_id'] ?? json['minigame_session_id']),
    weekNumber: J.asInt(json['week_number']),
    year: J.asInt(json['year']),
    startTime: J.asDate(json['start_time']),
    endTime: J.asDate(json['end_time']),
    questions: J.list(json['questions'], Game6Question.fromJson),
  );

  bool isClosed(DateTime now) => endTime != null && !now.isBefore(endTime!);

  @override
  List<Object?> get props => [
    sessionId,
    weekNumber,
    year,
    startTime,
    endTime,
    questions,
  ];
}

class CheckInStatus extends Equatable {
  final int currentStreak;
  final bool checkedInToday;
  final DateTime? lastCheckInDate;

  const CheckInStatus({
    this.currentStreak = 0,
    this.checkedInToday = false,
    this.lastCheckInDate,
  });

  factory CheckInStatus.fromJson(Map<String, dynamic> json) => CheckInStatus(
    currentStreak: J.intOr(json['current_streak']),
    checkedInToday: J.asBool(json['has_checked_in_today']),
    lastCheckInDate: J.asDate(json['last_check_in_date']),
  );

  @override
  List<Object?> get props => [currentStreak, checkedInToday, lastCheckInDate];
}

class CheckInResult extends Equatable {
  final double coinEarned;
  final double? coinBalance;
  final int currentStreak;
  final String? message;

  const CheckInResult({
    this.coinEarned = 0,
    this.coinBalance,
    this.currentStreak = 0,
    this.message,
  });

  factory CheckInResult.fromJson(Map<String, dynamic> json) => CheckInResult(
    coinEarned: J.asDouble(json['coin_earned']) ?? 0,
    coinBalance: J.asDouble(json['current_coin_balance']),
    currentStreak: J.intOr(json['current_streak']),
    message: J.asString(json['message']),
  );

  @override
  List<Object?> get props => [coinEarned, coinBalance, currentStreak, message];
}

/// GET /games/leaderboard/search
class LeaderboardSearchResult extends Equatable {
  final List<LeaderboardEntry> entries;
  final String? after;

  const LeaderboardSearchResult({this.entries = const [], this.after});

  bool get hasMore => after != null && after!.isNotEmpty;

  factory LeaderboardSearchResult.fromJson(Map<String, dynamic> json) {
    return LeaderboardSearchResult(
      entries: J.list(json['entries'], LeaderboardEntry.fromJson),
      after: J.asString(json['after']),
    );
  }

  @override
  List<Object?> get props => [entries, after];
}
