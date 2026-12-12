import '../../core/storage/local_storage.dart';

/// Nhớ trên máy các câu người dùng đã báo lỗi (kèm mô tả đã gửi) để hiện
/// "Đã báo lỗi" và điền sẵn khi sửa. Server không trả cờ này cho người báo.
class QuestionReportStore {
  final LocalStorage _storage;

  QuestionReportStore(this._storage);

  String _key(int userId, int questionId) =>
      '${LocalStorage.questionReportKeyPrefix}${userId}_$questionId';

  /// Mô tả đã gửi, null nếu chưa báo lỗi câu này trên máy.
  String? get(int userId, int questionId) =>
      _storage.getString(_key(userId, questionId));

  Future<void> set(int userId, int questionId, String description) =>
      _storage.setString(_key(userId, questionId), description);
}
