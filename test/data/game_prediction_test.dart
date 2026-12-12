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
  });
}
