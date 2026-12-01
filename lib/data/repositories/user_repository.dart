import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/services/blocked_users.dart';
import '../../core/network/api_endpoints.dart';
import '../../core/storage/credential_storage.dart';
import '../../core/storage/local_storage.dart';
import '../../core/utils/json_utils.dart';
import '../models/profile_model.dart';

/// Hồ sơ người dùng: `/users/me`, `/users/{id}`.
class UserRepository {
  final ApiClient _api;
  final LocalStorage _storage;
  final CredentialStorage _credentials;
  final BlockedUsers? _blocks;

  UserRepository(
    this._api,
    this._storage,
    this._credentials, {
    BlockedUsers? blocks,
  }) : _blocks = blocks;

  /// Hồ sơ cache gần nhất (hiển thị ngay khi mở app, trước khi gọi API).
  ProfileModel? get cachedMe {
    final json = _storage.cachedUser;
    return json == null ? null : ProfileModel.fromJson(json);
  }

  /// `GET /users/me`
  Future<ProfileModel> getMe() async {
    final me = await _api.get<ProfileModel>(
      ApiEndpoints.me,
      parser: (d) => ProfileModel.fromJson(J.asMap(d) ?? const {}),
    );
    await _storage.setCachedUser(me.toJson());
    // Thẻ "tài khoản đã lưu" ở màn Đăng nhập hiển thị đúng tên / ảnh mới nhất
    if ((me.email ?? '').isNotEmpty) {
      await _credentials.updateProfile(
        email: me.email!,
        fullName: me.fullName,
        avatarUrl: me.avatarUrl,
      );
    }
    return me;
  }

  /// `GET /users/{id}`
  Future<ProfileModel> getUser(int userId) async {
    _blocks?.requireVisible(userId);
    final data = await _api.get<Map<String, dynamic>>(
      ApiEndpoints.user(userId),
      parser: (d) => J.asMap(d) ?? const {},
    );
    _blocks?.requireVisible(userId);
    // QH-QA-017: profile trả sai chiều follow; stats khớp danh sách following.
    // Chỉ thay hai cờ follow, giữ nguyên quan hệ bạn bè và lời mời đang chờ.
    final follow = await _api.get<Map<String, dynamic>>(
      ApiEndpoints.userRelationshipStats(userId),
      parser: (d) => J.asMap(J.asMap(d)?['relationship_with_me']) ?? const {},
    );
    _blocks?.requireVisible(userId);
    if (follow['following'] is! bool || follow['followed_by'] is! bool) {
      throw const ApiException(
        type: ApiErrorType.server,
        message: 'Chưa xác định được trạng thái theo dõi. Vui lòng thử lại.',
      );
    }
    return ProfileModel.fromJson({
      ...data,
      'relationships': {
        ...?J.asMap(data['relationships']),
        'is_following': follow['following'],
        'is_followed': follow['followed_by'],
      },
    });
  }

  /// `PUT /users/me` - chỉ gửi những field có giá trị.
  Future<ProfileModel> updateMe({
    String? fullName,
    String? avatarUrl,
    String? coverUrl,
    String? bio,
    Gender? gender,
    DateTime? dateOfBirth,
    String? timezone,
  }) async {
    final body = <String, dynamic>{
      'full_name': ?fullName,
      'avatar_url': ?avatarUrl,
      'cover_url': ?coverUrl,
      'bio': ?bio,
      'gender': ?gender?.apiValue,
      if (dateOfBirth != null)
        'date_of_birth': dateOfBirth.toIso8601String().split('T').first,
      'timezone': ?timezone,
    };
    final me = await _api.put<ProfileModel>(
      ApiEndpoints.me,
      body: body,
      parser: (d) => ProfileModel.fromJson(J.asMap(d) ?? const {}),
    );
    await _storage.setCachedUser(me.toJson());
    return me;
  }
}
