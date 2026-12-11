import '../../core/config/app_config.dart';
import '../../core/services/blocked_users.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_endpoints.dart';
import '../../core/network/api_exception.dart';
import '../../core/utils/json_utils.dart';
import '../../core/storage/local_storage.dart';
import '../models/cursor_page.dart';
import '../models/feed_item.dart';
import '../models/post_model.dart';

/// Bảng tin trang chủ: GET /activity-feeds.
///
/// Activity Feed quản lý danh sách và pagination.
/// Post API là nguồn chuẩn cho nội dung các bài viết có localPost.
class FeedRepository {
  final ApiClient _api;
  final LocalStorage _storage;
  final BlockedUsers? _blocks;

  /// Các bản cập nhật phát sinh trong phiên hiện tại.
  ///
  /// Dùng để bảo vệ cập nhật mới nếu một request GET Post cũ
  /// hoàn tất sau khi người dùng vừa chỉnh sửa bài viết.
  final Map<int, PostModel> _localPostOverrides = {};

  FeedRepository(this._api, this._storage, {BlockedUsers? blocks})
    : _blocks = blocks;

  /// Trang đầu từ cache (null nếu chưa có).
  CursorPage<FeedItem>? get cachedFirstPage {
    final raw = _storage.homeFeedCache;
    if (raw == null) return null;

    try {
      return _withoutDeleted(CursorPage.fromJson(raw, FeedItem.fromJson));
    } catch (_) {
      return null;
    }
  }

  Future<CursorPage<FeedItem>> getFeed({
    String? after,
    int limit = AppConfig.defaultPageSize,
  }) async {
    Map<String, dynamic>? responseJson;

    final cachedPage = after == null ? cachedFirstPage : null;

    final freshPage = await _api.get<CursorPage<FeedItem>>(
      ApiEndpoints.activityFeeds,
      query: {'after': after, 'limit': limit},
      parser: (data) {
        responseJson = J.asMap(data);
        return CursorPage.fromJson(data, FeedItem.fromJson);
      },
    );

    if (after != null) {
      await _dropGhostsOfMine(freshPage);
      return _withoutDeleted(freshPage);
    }

    if (responseJson == null) {
      await _dropGhostsOfMine(freshPage);
      return _withoutDeleted(freshPage);
    }

    // Khôi phục localPost từ cache và các cập nhật trong phiên hiện tại.
    var mergedJson = _mergeCachedOverrides(
      responseJson!,
      cachedPage,
      _localPostOverrides,
    );

    // Xác thực các bài có localPost bằng GET /posts/{id}.
    mergedJson = await _hydrateLocalPosts(mergedJson);

    // Merge lần cuối để không ghi đè một cập nhật vừa phát sinh
    // trong lúc các request GET Post đang chạy.
    mergedJson = _mergeCachedOverrides(mergedJson, null, _localPostOverrides);

    await _storage.setHomeFeedCache(mergedJson);

    final result = CursorPage.fromJson(mergedJson, FeedItem.fromJson);

    await _dropGhostsOfMine(result);

    return _withoutDeleted(result);
  }

  /// Cập nhật PostModel mới nhất vào cache.
  ///
  /// Cập nhật bộ nhớ trước khi thực hiện I/O để refresh đang chạy
  /// có thể nhìn thấy bản cập nhật mới nhất.
  Future<void> updateCachedPost(PostModel post) async {
    _localPostOverrides[post.postId] = post;

    final raw = _storage.homeFeedCache;
    if (raw == null) return;

    final updatedJson = _replaceCachedPost(raw, post);
    if (updatedJson == null) return;

    await _storage.setHomeFeedCache(updatedJson);
  }

  /// Đồng bộ nội dung bài viết từ Post API.
  ///
  /// Chỉ xử lý FeedItem đã có localPost. Các item khác tiếp tục
  /// sử dụng snapshot rút gọn từ Activity Feed.
  Future<Map<String, dynamic>> _hydrateLocalPosts(
    Map<String, dynamic> feedJson,
  ) async {
    final rawItems = feedJson['items'];
    if (rawItems is! List) return feedJson;

    final hydratedItems = await Future.wait(
      rawItems.map((value) async {
        if (value is! Map) return value;

        final itemJson = Map<String, dynamic>.from(value);
        final item = FeedItem.fromJson(itemJson);
        final localPost = item.localPost;

        if (localPost == null) return value;

        // Ghi nhận override tại thời điểm bắt đầu request.
        final overrideAtStart = _localPostOverrides[localPost.postId];

        try {
          final serverPost = await _api.get<PostModel>(
            ApiEndpoints.post(localPost.postId),
            parser: (data) {
              final json = J.asMap(data);
              if (json == null) {
                throw const FormatException('Invalid post response');
              }
              return PostModel.fromJson(json);
            },
          );

          // Nếu người dùng vừa chỉnh sửa trong lúc GET đang chạy,
          // ưu tiên bản cập nhật mới phát sinh trong phiên hiện tại.
          final latestOverride = _localPostOverrides[localPost.postId];

          final PostModel resolvedPost;

          if (latestOverride != null &&
              !identical(latestOverride, overrideAtStart)) {
            resolvedPost = latestOverride;
          } else {
            resolvedPost = serverPost;

            // GET đã xác thực thành công. Không cần giữ override cũ
            // trong bộ nhớ nữa; cache sẽ lưu serverPost.
            if (identical(latestOverride, overrideAtStart)) {
              _localPostOverrides.remove(localPost.postId);
            }
          }

          itemJson['local_post'] = resolvedPost.toJson();
          return itemJson;
        } on ApiException catch (e) {
          if (e.type == ApiErrorType.notFound) {
            await _storage.addDeletedPostId(localPost.postId);
          }

          // Lỗi mạng/server: giữ localPost để feed không mất nội dung.
          return value;
        }
      }),
    );

    return {...feedJson, 'items': hydratedItems};
  }

  /// Merge localPost từ cache và các cập nhật trong phiên hiện tại.
  ///
  /// Ưu tiên local override trong phiên hiện tại hơn cache cũ.
  Map<String, dynamic> _mergeCachedOverrides(
    Map<String, dynamic> freshJson,
    CursorPage<FeedItem>? cachedPage,
    Map<int, PostModel> localOverrides,
  ) {
    final cachedPosts = <int, PostModel>{};

    if (cachedPage != null) {
      for (final item in cachedPage.items) {
        final post = item.localPost;
        if (post != null) {
          cachedPosts[post.postId] = post;
        }
      }
    }

    cachedPosts.addAll(localOverrides);

    if (cachedPosts.isEmpty) return freshJson;

    final rawItems = freshJson['items'];
    if (rawItems is! List) return freshJson;

    var changed = false;

    final mergedItems = rawItems.map((value) {
      if (value is! Map) return value;

      final itemJson = Map<String, dynamic>.from(value);
      final item = FeedItem.fromJson(itemJson);
      final postId = item.postId;

      if (postId == null) return value;

      final cachedPost = cachedPosts[postId];
      if (cachedPost == null) return value;

      itemJson['local_post'] = cachedPost.toJson();
      changed = true;

      return itemJson;
    }).toList();

    if (!changed) return freshJson;

    return {...freshJson, 'items': mergedItems};
  }

  /// Thay local_post của các item tương ứng trong cache.
  Map<String, dynamic>? _replaceCachedPost(
    Map<String, dynamic> raw,
    PostModel post,
  ) {
    final rawItems = raw['items'];
    if (rawItems is! List) return null;

    var changed = false;

    final updatedItems = rawItems.map((value) {
      if (value is! Map) return value;

      final itemJson = Map<String, dynamic>.from(value);
      final item = FeedItem.fromJson(itemJson);

      if (item.postId != post.postId) return value;

      itemJson['local_post'] = post.toJson();
      changed = true;

      return itemJson;
    }).toList();

    if (!changed) return null;

    return {...raw, 'items': updatedItems};
  }

  /// Kiểm tra các bài của chính mình chưa có localPost.
  ///
  /// Các bài đã được _hydrateLocalPosts kiểm tra thì không gọi GET lần hai.
  Future<void> _dropGhostsOfMine(CursorPage<FeedItem> page) async {
    final myId = J.asInt(_storage.cachedUser?['user_id']);
    if (myId == null) return;

    final deleted = _storage.deletedPostIds;

    final mine = page.items.where(
      (item) =>
          item.postId != null &&
          item.actor?.userId == myId &&
          item.localPost == null &&
          !deleted.contains(item.postId),
    );

    await Future.wait(
      mine.map((item) async {
        try {
          await _api.get<void>(ApiEndpoints.post(item.postId!), parser: (_) {});
        } on ApiException catch (e) {
          if (e.type == ApiErrorType.notFound) {
            await _storage.addDeletedPostId(item.postId!);
          }
        }
      }),
    );
  }

  /// Ẩn các bài đã xoá hoặc bị chặn.
  CursorPage<FeedItem> _withoutDeleted(CursorPage<FeedItem> page) {
    final deleted = _storage.deletedPostIds;

    return page.filtered(
      (item) =>
          !deleted.contains(item.postId) &&
          !(_blocks?.contains(item.actor?.userId) ?? false) &&
          !(_blocks?.contains(item.toPost()?.author.userId) ?? false),
    );
  }
}
