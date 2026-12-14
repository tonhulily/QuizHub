import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/data/models/game_models.dart';

GamePrediction _p(
  String type, {
  String status = 'RESOLVED',
  bool? isCorrect,
  Map<String, dynamic>? prediction,
  Map<String, dynamic>? actual,
}) => GamePrediction.fromJson({
  'prediction_id': 1,
  'game_type': type,
  'status': status,
  'is_correct': ?isCorrect,
  'prediction_data': ?prediction,
  'actual_data': ?actual,
});

void main() {
  group('Minigame 3', () {
    test('đọc outcome, số câu khớp / không khớp và từng câu', () {
      final g = _p(
        'GAME_3_AUTHOR_CONFIDENCE',
        prediction: {
          'questions': [
            {'question_id': 2, 'order': 2, 'confidence': 4},
            {'question_id': 1, 'order': 1, 'confidence': 3},
          ],
        },
        actual: {
          'outcome': 'WON',
          'matched_count': 1,
          'unmatched_count': 1,
          'questions': [
            {
              'question_id': 1,
              'question_code': 'Q001',
              'average_rating': 3.25,
              'rating_count': 8,
              'verdict': 'MATCHED',
            },
            {
              'question_id': 2,
              'question_code': 'Q002',
              'avg_rating': '1.5',
              'ratings_count': 4,
              'matched': false,
              'comment': 'Tác giả tự tin quá mức',
            },
          ],
        },
      ).game3!;

      expect(g.outcome, Game3Outcome.won);
      expect(g.matchedCount, 1);
      expect(g.unmatchedCount, 1);
      // Gộp độ tự tin đã khai (prediction_data) theo question_id, xếp theo thứ tự
      final [q1, q2] = g.questions;
      expect(q1.questionCode, 'Q001');
      expect(q1.order, 1);
      expect(q1.confidence, 3);
      expect(q1.averageRating, 3.25);
      expect(q1.ratingCount, 8);
      expect(q1.verdict, 'Khớp');
      expect(q1.matched, isTrue);
      expect(q2.confidence, 4);
      expect(q2.averageRating, 1.5);
      expect(q2.verdict, 'Tác giả tự tin quá mức');
      expect(q2.matched, isFalse);
    });

    test('LOST / INSUFFICIENT_RATINGS', () {
      expect(
        _p(
          'GAME_3_AUTHOR_CONFIDENCE',
          actual: {'outcome': 'lost'},
        ).game3!.outcome,
        Game3Outcome.lost,
      );
      expect(
        _p(
          'GAME_3_AUTHOR_CONFIDENCE',
          actual: {'outcome': 'INSUFFICIENT_RATINGS'},
        ).game3!.outcome,
        Game3Outcome.insufficientRatings,
      );
    });

    test('thiếu số khớp thì đếm từ từng câu; thiếu hết thì null', () {
      final g = _p(
        'GAME_3_AUTHOR_CONFIDENCE',
        actual: {
          'results': [
            {'verdict': 'MATCHED'},
            {'verdict': 'UNMATCHED'},
            {'verdict': 'UNMATCHED'},
          ],
        },
      ).game3!;
      expect(g.matchedCount, 1);
      expect(g.unmatchedCount, 2);
      expect(g.outcome, isNull);

      final empty = _p('GAME_3_AUTHOR_CONFIDENCE').game3!;
      expect(empty.outcome, isNull);
      expect(empty.matchedCount, isNull);
      expect(empty.unmatchedCount, isNull);
      expect(empty.questions, isEmpty);
    });

    test('dữ liệu sai kiểu không làm lỗi', () {
      final g = _p(
        'GAME_3_AUTHOR_CONFIDENCE',
        actual: {
          'outcome': 42,
          'matched_count': 'abc',
          'questions': ['x', 1, null, <String, dynamic>{}],
        },
      ).game3!;
      expect(g.outcome, isNull);
      expect(g.matchedCount, isNull);
      expect(g.questions, hasLength(1));
      expect(g.questions.single.verdict, isNull);
    });
  });

  group('Minigame 5', () {
    test('chưa tổng kết: chờ giảng viên thẩm định', () {
      final g = _p(
        'GAME_5_REPORT_ERROR',
        status: 'PENDING',
        prediction: {
          'question_id': 9,
          'question_code': 'Q009',
          'reason': 'Đáp án B mới đúng',
        },
      ).game5!;
      expect(g.verdict, Game5Verdict.pending);
      expect(g.questionCode, 'Q009');
      expect(g.reason, 'Đáp án B mới đúng');
    });

    test('được chấp nhận: cộng điểm', () {
      final g = _p(
        'GAME_5_REPORT_ERROR',
        isCorrect: true,
        prediction: {'question_id': 9},
        actual: {'status': 'ACCEPTED', 'reward_points': 5},
      ).game5!;
      expect(g.verdict, Game5Verdict.accepted);
      expect(g.points, 5);
    });

    test('bị từ chối, kèm lý do; thiếu verdict thì dựa is_correct', () {
      final g = _p(
        'GAME_5_REPORT_ERROR',
        actual: {'verdict': 'REJECTED', 'reject_reason': 'Câu không sai'},
      ).game5!;
      expect(g.verdict, Game5Verdict.rejected);
      expect(g.lecturerNote, 'Câu không sai');
      expect(g.questionCode, isNull);

      expect(
        _p('GAME_5_REPORT_ERROR', isCorrect: true).game5!.verdict,
        Game5Verdict.accepted,
      );
      expect(
        _p('GAME_5_REPORT_ERROR', isCorrect: false).game5!.verdict,
        Game5Verdict.rejected,
      );
    });
  });

  group('Minigame 6', () {
    test('đếm số câu đã chọn, đọc số câu đúng nếu có', () {
      final g = _p(
        'GAME_6_LLM_IDENTIFICATION',
        isCorrect: true,
        prediction: {
          'minigame_session_id': 3,
          'selected_llm_question_ids': [105, 107],
        },
        actual: {'correct_count': 6, 'total_count': 7},
      );
      expect(g.game6!.selectedCount, 2);
      expect(g.game6!.correctCount, 6);
      expect(g.game6!.totalCount, 7);
      expect(g.predictionText, 'Chọn 2 câu do AI tạo');
    });

    test('thiếu dữ liệu thì null, không lỗi', () {
      final g = _p('GAME_6_LLM_IDENTIFICATION').game6!;
      expect(g.selectedCount, isNull);
      expect(g.correctCount, isNull);
    });
  });

  test('game khác không có kết quả Game 3/5/6', () {
    final p = _p('GAME_1_PARTICIPANTS', prediction: {'predicted_count': 4});
    expect(p.game3, isNull);
    expect(p.game5, isNull);
    expect(p.game6, isNull);
  });

  group('khoá camelCase như backend trả', () {
    GamePrediction make(
      String type,
      Map<String, dynamic> prediction, [
      Map<String, dynamic> actual = const {},
    ]) => GamePrediction.fromJson({
      'prediction_id': 1,
      'game_type': type,
      'prediction_data': prediction,
      'actual_data': actual,
      'status': 'RESOLVED',
    });

    test('Minigame 2', () {
      final p = make('GAME_2_APPROVED_QUESTIONS', {
        'predictedLlmCount': 2,
        'predictedHumanCount': 3,
      });
      expect(p.predictionText, '2 câu AI · 3 câu tự soạn');
    });

    test('Minigame 3 gộp đúng theo questionId', () {
      final r = make(
        'GAME_3_AUTHOR_CONFIDENCE',
        {
          'questions': [
            {'questionId': 9, 'declaredConfidence': 3},
          ],
        },
        {
          'questionResults': [
            {'questionId': 9, 'averageRating': 2.5, 'ratingCount': 4},
          ],
          'matchedCount': 1,
        },
      ).game3!;
      expect(r.matchedCount, 1);
      expect(r.questions.single.confidence, 3);
      expect(r.questions.single.averageRating, 2.5);
      expect(r.questions.single.ratingCount, 4);
    });

    test('Minigame 5 và 6', () {
      expect(
        make('GAME_5_REPORT_ERROR', {'questionId': 7}).game5!.questionId,
        7,
      );
      final six = make(
        'GAME_6_LLM_IDENTIFICATION',
        {
          'selectedLlmQuestionIds': [1, 2],
        },
        {'correctCount': 1, 'totalCount': 2},
      );
      expect(six.predictionText, 'Chọn 2 câu do AI tạo');
      expect(six.game6!.correctCount, 1);
    });
  });
}
