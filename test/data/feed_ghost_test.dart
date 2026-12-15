import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/core/network/api_client.dart';
import 'package:quizhub/core/network/session_events.dart';
import 'package:quizhub/core/storage/local_storage.dart';
import 'package:quizhub/core/storage/token_storage.dart';
import 'package:quizhub/data/models/feed_item.dart';
import 'package:quizhub/data/repositories/feed_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quizhub/data/models/post_model.dart';

class _Adapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions o) handler;
  final List<String> paths = [];
  _Adapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add(options.path);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, Map<String, dynamic> body) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

class _Tokens extends TokenStorage {
  @override
  String? get accessToken => 'a';
  @override
  String? get refreshToken => 'r';
  @override
  bool get hasTokens => true;
  @override
  Future<void> load() async {}
}

Map<String, dynamic> _item(int postId, int actorId) => {
  'feed_id': postId,
  'target_type': 'POST',
  'target_id': postId,
  'action_type': 'CREATED_POST',
  'actor': {'user_id': actorId, 'full_name': 'User $actorId'},
  'content': {'title': 'bài $postId', 'media_url': 'https://x/$postId.jpg'},
  'created_at': '2026-10-18T09:00:00Z',
};

PostModel _post({
  int postId = 5,
  String content = 'Nội dung mới',
  String visibility = 'FRIENDS',
  List<Map<String, dynamic>>? media,
}) {
  return PostModel.fromJson({
    'post_id': postId,
    'content': content,
    'post_type': 'SOCIAL_POST',
    'media_urls': media ??
        [
          {
            'key': 'image-1',
            'url': 'https://x/new.jpg',
            'type': 'IMAGE',
          },
        ],
    'visibility': visibility,
    'author': {
      'user_id': 325,
      'full_name': 'User 325',
      'avatar_url': 'https://x/avatar.jpg',
    },
    'react_count': 10,
    'comment_count': 3,
    'reacted_by_me': true,
    'created_at': '2026-10-18T09:00:00Z',
    'updated_at': '2026-10-19T10:00:00Z',
  });
}

void main() {
  test('FeedItem preserves localPost through JSON serialization', () {
    final post = _post();

    final item = FeedItem.fromJson({
      ..._item(5, 325),
      'local_post': post.toJson(),
    });

    expect(item.localPost, isNotNull);
    expect(item.localPost!.postId, 5);
    expect(item.localPost!.content, 'Nội dung mới');
    expect(item.localPost!.visibility, PostVisibility.friends);
    expect(item.localPost!.media.single.url, 'https://x/new.jpg');

    final restored = FeedItem.fromJson(item.toJson());

    expect(restored, item);
    expect(restored.localPost, isNotNull);
    expect(restored.toPost()!.content, 'Nội dung mới');
  });

  test('feed snapshot {title, media_url} is shown as text + image', () {
    final item = FeedItem.fromJson({
      ..._item(5, 325),
      'content': {'title': 'Abc', 'media_url': 'https://x/a.jpg'},
    });

    final post = item.toPost()!;
    expect(post.content, 'Abc');
    expect(post.media.length, 1);
    expect(post.media.first.url, 'https://x/a.jpg');
    expect(post.media.first.isVideo, false);
  });

  test('feed snapshot with video url and empty title', () {
    final item = FeedItem.fromJson({
      ..._item(6, 325),
      'content': {'title': '', 'media_url': 'https://x/v.mp4?sig=1'},
    });

    final post = item.toPost()!;
    expect(post.content, '');
    expect(post.media.single.isVideo, true);
  });

  test('full post content is not overwritten by the snapshot mapping', () {
    final item = FeedItem.fromJson({
      ..._item(7, 325),
      'content': {
        'content': 'Nội dung đầy đủ',
        'title': 'Tiêu đề',
        'media_urls': [
          {'url': 'https://x/1.jpg', 'type': 'IMAGE'},
        ],
      },
    });

    final post = item.toPost()!;
    expect(post.content, 'Nội dung đầy đủ');
    expect(post.media.single.url, 'https://x/1.jpg');
  });

  group('FeedRepository removes ghosts of my own deleted posts', () {
    late LocalStorage storage;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      storage = LocalStorage(await SharedPreferences.getInstance());
      await storage.setCachedUser({'user_id': 325});
    });

    FeedRepository repoWith(_Adapter adapter) => FeedRepository(
      ApiClient(
        tokens: _Tokens(),
        events: SessionEvents(),
        baseUrl: 'https://example.com/api/v1',
        adapter: adapter,
      ),
      storage,
    );

    test('404 on my post hides it and remembers the id', () async {
      final adapter = _Adapter((o) {
        if (o.path == '/activity-feeds') {
          return _json(200, {
            'code': '0000',
            'message': 'ok',
            'data': {
              'items': [
                _item(2, 325), // của mình, đã xoá (404)
                _item(3, 325), // của mình, còn tồn tại
                _item(4, 99), // của người khác -> không cần kiểm tra
              ],
              'pagination': {'after': null, 'has_next': false},
            },
          });
        }
        if (o.path == '/posts/2') {
          return _json(404, {'code': '4040', 'message': 'Post not found'});
        }
        return _json(200, {'code': '0000', 'message': 'ok', 'data': null});
      });

      final page = await repoWith(adapter).getFeed();

      expect(page.items.map((i) => i.postId), [3, 4]);
      expect(storage.deletedPostIds, {2});
      expect(adapter.paths, containsAll(['/posts/2', '/posts/3', '/posts/4']));
    });

    test('network failure keeps the post (no false deletion)', () async {
      final adapter = _Adapter((o) {
        if (o.path == '/activity-feeds') {
          return _json(200, {
            'code': '0000',
            'message': 'ok',
            'data': {
              'items': [_item(2, 325)],
              'pagination': {'after': null, 'has_next': false},
            },
          });
        }
        return _json(500, {'code': '5000', 'message': 'boom'});
      });

      final page = await repoWith(adapter).getFeed();

      expect(page.items.map((i) => i.postId), [2]);
      expect(storage.deletedPostIds, isEmpty);
    });
  });

  group('FeedRepository preserves locally updated posts', () {
    late LocalStorage storage;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      storage = LocalStorage(await SharedPreferences.getInstance());
      await storage.setCachedUser({'user_id': 325});
    });

    FeedRepository repoWith(_Adapter adapter) => FeedRepository(
      ApiClient(
        tokens: _Tokens(),
        events: SessionEvents(),
        baseUrl: 'https://example.com/api/v1',
        adapter: adapter,
      ),
      storage,
    );

    Map<String, dynamic> feedResponse({
      required List<Map<String, dynamic>> items,
      String? after,
      bool hasNext = false,
    }) {
      return {
        'code': '0000',
        'message': 'ok',
        'data': {
          'items': items,
          'pagination': {
            'after': after,
            'has_next': hasNext,
          },
        },
      };
    }

    test('bài người khác sửa được hiện nội dung mới ở mọi trang', () async {
      final adapter = _Adapter((o) {
        if (o.path == '/activity-feeds') {
          return _json(
            200,
            feedResponse(
              items: [
                _item(5, 99),
                _item(6, 99), // không còn được xem
                {
                  ..._item(7, 99),
                  'actor': {'user_id': null, 'full_name': 'Hệ thống'},
                },
              ],
            ),
          );
        }
        if (o.path == '/posts/5') {
          return _json(200, {
            'code': '0000',
            'message': 'ok',
            'data': _post(content: 'Nội dung đã sửa').toJson(),
          });
        }
        return _json(403, {'code': '4030', 'message': 'Forbidden'});
      });
      final repo = repoWith(adapter);

      for (final after in [null, 'trang-2']) {
        final page = await repo.getFeed(after: after);

        expect(page.items.map((i) => i.postId), [5, 7]);
        expect(page.items.first.toPost()!.content, 'Nội dung đã sửa');
        // Bài thông báo của hệ thống giữ nguyên bản chụp.
        expect(page.items.last.toPost()!.content, 'bài 7');
      }
      expect(adapter.paths, isNot(contains('/posts/7')));
      // Không ghi nhớ lâu dài bài của người khác.
      expect(storage.deletedPostIds, isEmpty);
    });

    test('updateCachedPost updates only the matching post', () async {
      await storage.setHomeFeedCache({
        'items': [
          _item(5, 99),
          _item(6, 99),
        ],
        'pagination': {
          'after': null,
          'has_next': false,
        },
      });

      final repo = repoWith(
        _Adapter((o) => _json(500, {'message': 'unused'})),
      );

      await repo.updateCachedPost(
        _post(
          postId: 5,
          content: 'Nội dung đã sửa',
        ),
      );

      final cached = repo.cachedFirstPage!;

      expect(cached.items, hasLength(2));

      final updatedItem = cached.items.firstWhere(
        (item) => item.postId == 5,
      );

      final untouchedItem = cached.items.firstWhere(
        (item) => item.postId == 6,
      );

      expect(updatedItem.localPost, isNotNull);
      expect(updatedItem.toPost()!.content, 'Nội dung đã sửa');

      // Item khác không bị thay đổi.
      expect(untouchedItem.localPost, isNull);
      expect(untouchedItem.toPost()!.content, 'bài 6');
    });

    test('updateCachedPost does nothing when post is absent from cache',
        () async {
      final originalCache = {
        'items': [_item(6, 99)],
        'pagination': {
          'after': null,
          'has_next': false,
        },
      };

      await storage.setHomeFeedCache(originalCache);

      final repo = repoWith(
        _Adapter((o) => _json(500, {'message': 'unused'})),
      );

      await repo.updateCachedPost(
        _post(postId: 5),
      );

      expect(storage.homeFeedCache, originalCache);
    });

    test('refresh preserves local post when activity feed returns stale data',
        () async {
      // Cache ban đầu chứa snapshot cũ.
      await storage.setHomeFeedCache({
        'items': [
          _item(5, 99),
        ],
        'pagination': {
          'after': null,
          'has_next': false,
        },
      });

      final repo = repoWith(
        _Adapter((o) {
          if (o.path == '/activity-feeds') {
            // Backend vẫn trả snapshot cũ.
            return _json(
              200,
              feedResponse(
                items: [
                  _item(5, 99),
                ],
              ),
            );
          }

          return _json(500, {'message': 'unexpected request'});
        }),
      );

      // Client đã nhận được bản cập nhật mới từ GET /posts/5.
      await repo.updateCachedPost(
        _post(
          postId: 5,
          content: 'Nội dung đã chỉnh sửa',
          visibility: 'ONLY_ME',
          media: [
            {
              'key': 'new-image',
              'url': 'https://x/updated.jpg',
              'type': 'IMAGE',
            },
            {
              'key': 'new-video',
              'url': 'https://x/updated.mp4',
              'type': 'VIDEO',
            },
          ],
        ),
      );

      // Refresh vẫn nhận snapshot cũ từ backend.
      final page = await repo.getFeed();

      expect(page.items, hasLength(1));

      final item = page.items.single;
      final post = item.toPost()!;

      // Nội dung mới được ưu tiên.
      expect(post.content, 'Nội dung đã chỉnh sửa');

      // Visibility mới được giữ.
      expect(post.visibility, PostVisibility.onlyMe);

      // Danh sách media mới được giữ, bao gồm cả thêm/xóa ảnh.
      expect(post.media, hasLength(2));
      expect(post.media[0].url, 'https://x/updated.jpg');
      expect(post.media[1].url, 'https://x/updated.mp4');
      expect(post.media[1].isVideo, true);

      // Metadata của FeedItem vẫn đến từ snapshot feed.
      expect(item.feedId, 5);
      expect(item.targetId, 5);
      expect(item.actionType, 'CREATED_POST');
    });

    test('refresh persists merged localPost in cache', () async {
      await storage.setHomeFeedCache({
        'items': [
          _item(5, 99),
        ],
        'pagination': {
          'after': null,
          'has_next': false,
        },
      });

      final repo = repoWith(
        _Adapter((o) {
          if (o.path == '/activity-feeds') {
            return _json(
              200,
              feedResponse(
                items: [_item(5, 99)],
                after: 'cursor-2',
                hasNext: true,
              ),
            );
          }

          return _json(500, {'message': 'unexpected request'});
        }),
      );

      await repo.updateCachedPost(
        _post(
          postId: 5,
          content: 'Nội dung mới',
        ),
      );

      await repo.getFeed();

      // Tạo repository mới để mô phỏng lần đọc cache sau khi mở lại app.
      final restoredRepo = repoWith(
        _Adapter((o) => _json(500, {'message': 'unused'})),
      );

      final restoredPage = restoredRepo.cachedFirstPage!;

      expect(restoredPage.items, hasLength(1));
      expect(restoredPage.items.single.toPost()!.content, 'Nội dung mới');

      // Pagination phải lấy từ response mới.
      expect(restoredPage.after, 'cursor-2');
      expect(restoredPage.hasNext, true);
    });

    test('refresh preserves unknown response metadata', () async {
      await storage.setHomeFeedCache({
        'items': [_item(5, 99)],
        'pagination': {
          'after': null,
          'has_next': false,
        },
      });

      final repo = repoWith(
        _Adapter((o) {
          if (o.path == '/activity-feeds') {
            return _json(
              200,
              {
                'code': '0000',
                'message': 'ok',
                'data': {
                  'items': [_item(5, 99)],
                  'pagination': {
                    'after': 'cursor-3',
                    'has_next': true,
                  },
                  'custom_metadata': {
                    'version': 7,
                  },
                },
              },
            );
          }

          return _json(500, {'message': 'unexpected request'});
        }),
      );

      await repo.updateCachedPost(
        _post(postId: 5, content: 'Nội dung mới'),
      );

      await repo.getFeed();

      expect(
        storage.homeFeedCache!['custom_metadata'],
        {'version': 7},
      );
    });
  });
}
