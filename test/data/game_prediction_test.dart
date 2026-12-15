import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/data/models/game_models.dart';

void main() {
  group('Lịch sử dự đoán', () {
    GamePrediction game2(Map<String, dynamic> data) => GamePrediction(
      predictionId: 1,
      gameType: GameType.approvedQuestions,
      predictionData: data,
    );

    test('Game 2 đọc được cả camelCase lẫn snake_case', () {
      expect(
        game2({
          'predictedLlmCount': 2,
          'predictedHumanCount': 0,
        }).predictionText,
        '2 câu AI · 0 câu tự soạn',
      );
      expect(
        game2({
          'predicted_llm_count': 1,
          'predicted_human_count': 3,
        }).predictionText,
        '1 câu AI · 3 câu tự soạn',
      );
    });

    test('Game 5: đọc id câu bị báo lỗi ở cả hai kiểu khoá', () {
      for (final key in ['question_id', 'questionId']) {
        final p = GamePrediction.fromJson({
          'game_type': 'GAME_5_REPORT_ERROR',
          'target_type': 'SESSION',
          'target_id': 9,
          'prediction_data': {key: 1158},
        });
        expect(p.reportedQuestionId, 1158, reason: key);
      }
    });
  });
}
