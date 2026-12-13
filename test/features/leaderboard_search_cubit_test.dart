
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/data/models/game_models.dart';
import 'package:quizhub/data/repositories/game_repository.dart';
import 'package:quizhub/features/minigame/cubit/leaderboard_search_cubit.dart';

class _SearchCall {
  final String query;
  final LeaderboardPeriod period;
  final int? subjectId;
  final String? after;

  const _SearchCall({
    required this.query,
    required this.period,
    this.subjectId,
    this.after,
  });
}

class _FakeGameRepository implements GameRepository {
  final calls = <_SearchCall>[];

  Future<LeaderboardSearchResult> Function(
    String query,
    LeaderboardPeriod period,
    int? subjectId,
    String? after,
  )? searchHandler;

  @override
  Future<LeaderboardSearchResult> searchLeaderboard({
    required String query,
    LeaderboardPeriod period = LeaderboardPeriod.semester,
    int? subjectId,
    String? after,
  }) {
    calls.add(
      _SearchCall(
        query: query,
        period: period,
        subjectId: subjectId,
        after: after,
      ),
    );

    return searchHandler?.call(query, period, subjectId, after) ??
        Future.value(_page());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LeaderboardEntry _entry({
  int rank = 1,
  int userId = 1,
  String userCode = '20210001',
  String fullName = 'Nguyễn Văn A',
  bool isCurrentUser = false,
}) {
  return LeaderboardEntry.fromJson({
    'rank': rank,
    'user_id': userId,
    'user_code': userCode,
    'full_name': fullName,
    'avatar_url': null,
    'frame_url': null,
    'total_points': 100.0,
    'is_current_user': isCurrentUser,
  });
}

LeaderboardSearchResult _page({
  List<LeaderboardEntry> entries = const [],
  String? after,
}) {
  return LeaderboardSearchResult(
    entries: entries,
    after: after,
  );
}

void main() {
  late _FakeGameRepository repository;
  late LeaderboardSearchCubit cubit;

  setUp(() {
    repository = _FakeGameRepository();
    cubit = LeaderboardSearchCubit(repository);
  });

  tearDown(() async {
    await cubit.close();
  });

  group('LeaderboardSearchCubit', () {
    test('query một ký tự không gọi repository', () async {
      cubit.updateQuery('H');

      expect(repository.calls, isEmpty);
      expect(cubit.state.query, 'H');
      expect(cubit.state.status, LeaderboardSearchStatus.idle);
      expect(cubit.state.entries, isEmpty);
    });

    test('query rỗng không gọi repository', () async {
      cubit.updateQuery('');

      expect(repository.calls, isEmpty);
      expect(cubit.state.query, isEmpty);
      expect(cubit.state.status, LeaderboardSearchStatus.idle);
    });

    test('query dài hơn 100 ký tự không gọi repository', () async {
      final query = 'a' * 101;

      cubit.updateQuery(query);

      expect(repository.calls, isEmpty);
      expect(cubit.state.status, LeaderboardSearchStatus.idle);
    });

    test('chỉ tìm kiếm sau khi debounce 400 ms', () async {
      repository.searchHandler = (query, period, subjectId, after) async {
        return _page(entries: [_entry()]);
      };

      cubit.updateQuery('Hi');

      // Chưa hết debounce nên chưa gọi API.
      expect(repository.calls, isEmpty);

      await Future<void>.delayed(const Duration(milliseconds: 450));

      expect(repository.calls, hasLength(1));
      expect(repository.calls.single.query, 'Hi');
      expect(cubit.state.status, LeaderboardSearchStatus.success);
      expect(cubit.state.entries, hasLength(1));
    });

    test('trim query trước khi tìm kiếm', () async {
      repository.searchHandler = (query, period, subjectId, after) async {
        return _page(entries: [_entry()]);
      };

      cubit.updateQuery('  Hiếu  ');

      await Future<void>.delayed(const Duration(milliseconds: 450));

      expect(repository.calls, hasLength(1));
      expect(repository.calls.single.query, 'Hiếu');
      expect(cubit.state.query, '  Hiếu  ');
    });

    test('query mới hủy debounce của query cũ', () async {
      repository.searchHandler = (query, period, subjectId, after) async {
        return _page(entries: [_entry(fullName: query)]);
      };

      cubit.updateQuery('Hi');
      await Future<void>.delayed(const Duration(milliseconds: 200));

      cubit.updateQuery('Hiếu');

      await Future<void>.delayed(const Duration(milliseconds: 450));

      expect(repository.calls, hasLength(1));
      expect(repository.calls.single.query, 'Hiếu');
      expect(cubit.state.entries.single.fullName, 'Hiếu');
    });

    test('đổi period tìm kiếm lại với phạm vi mới', () async {
      repository.searchHandler = (query, period, subjectId, after) async {
        return _page(entries: [_entry()]);
      };

      cubit.updateQuery('Hiếu');
      await Future<void>.delayed(const Duration(milliseconds: 450));

      cubit.updateScope(
        period: LeaderboardPeriod.subject,
        subjectId: 10,
      );

      await Future<void>.delayed(Duration.zero);

      expect(repository.calls, hasLength(2));

      final call = repository.calls.last;
      expect(call.query, 'Hiếu');
      expect(call.period, LeaderboardPeriod.subject);
      expect(call.subjectId, 10);
    });

    test('chuyển về học kỳ thì không gửi subjectId cũ', () async {
      repository.searchHandler = (query, period, subjectId, after) async {
        return _page(entries: [_entry()]);
      };

      cubit.updateQuery('Hiếu');
      await Future<void>.delayed(const Duration(milliseconds: 450));

      cubit.updateScope(
        period: LeaderboardPeriod.subject,
        subjectId: 10,
      );
      await Future<void>.delayed(Duration.zero);

      cubit.updateScope(
        period: LeaderboardPeriod.semester,
      );
      await Future<void>.delayed(Duration.zero);

      expect(repository.calls, hasLength(3));
      expect(repository.calls.last.period, LeaderboardPeriod.semester);
      expect(repository.calls.last.subjectId, isNull);
      expect(cubit.state.subjectId, isNull);
    });

    test('response cũ không ghi đè kết quả mới', () async {
      final first = Completer<LeaderboardSearchResult>();
      final second = Completer<LeaderboardSearchResult>();

      repository.searchHandler = (query, period, subjectId, after) {
        return query == 'first' ? first.future : second.future;
      };

      cubit.updateQuery('first');
      final firstSearch = cubit.searchNow();

      cubit.updateQuery('second');
      final secondSearch = cubit.searchNow();

      second.complete(
        _page(entries: [_entry(userId: 2, fullName: 'Second')]),
      );
      await secondSearch;

      first.complete(
        _page(entries: [_entry(userId: 1, fullName: 'First')]),
      );
      await firstSearch;

      expect(cubit.state.query, 'second');
      expect(cubit.state.entries, hasLength(1));
      expect(cubit.state.entries.single.userId, 2);
      expect(cubit.state.entries.single.fullName, 'Second');
    });

    test('tìm kiếm thất bại chuyển sang failure', () async {
      repository.searchHandler = (query, period, subjectId, after) async {
        throw Exception('search failed');
      };

      cubit.updateQuery('Hiếu');
      await cubit.searchNow();

      expect(cubit.state.status, LeaderboardSearchStatus.failure);
      expect(cubit.state.error.toString(), contains('search failed'));
    });

    test('retry tìm kiếm lại trang đầu', () async {
      var attempt = 0;

      repository.searchHandler = (query, period, subjectId, after) async {
        attempt++;

        if (attempt == 1) {
          throw Exception('temporary error');
        }

        return _page(entries: [_entry()]);
      };

      cubit.updateQuery('Hiếu');
      await cubit.searchNow();

      expect(cubit.state.status, LeaderboardSearchStatus.failure);

      await cubit.retry();

      expect(attempt, 2);
      expect(cubit.state.status, LeaderboardSearchStatus.success);
      expect(cubit.state.entries, hasLength(1));
    });

    test('loadMore gửi after cursor và nối kết quả', () async {
      repository.searchHandler = (query, period, subjectId, after) async {
        if (after == null) {
          return _page(
            entries: [_entry(userId: 1, rank: 1)],
            after: 'cursor-001',
          );
        }

        return _page(
          entries: [_entry(userId: 2, rank: 2)],
          after: null,
        );
      };

      cubit.updateQuery('Hiếu');
      await cubit.searchNow();

      await cubit.loadMore();

      expect(repository.calls, hasLength(2));
      expect(repository.calls.last.after, 'cursor-001');

      expect(cubit.state.entries, hasLength(2));
      expect(
        cubit.state.entries.map((entry) => entry.userId),
        [1, 2],
      );
      expect(cubit.state.hasMore, isFalse);
      expect(cubit.state.isLoadingMore, isFalse);
    });

    test('loadMore không thêm entry trùng userId', () async {
      repository.searchHandler = (query, period, subjectId, after) async {
        if (after == null) {
          return _page(
            entries: [_entry(userId: 1)],
            after: 'cursor-001',
          );
        }

        return _page(
          entries: [
            _entry(userId: 1, rank: 1),
            _entry(userId: 2, rank: 2),
          ],
        );
      };

      cubit.updateQuery('Hiếu');
      await cubit.searchNow();

      await cubit.loadMore();

      expect(cubit.state.entries, hasLength(2));
      expect(
        cubit.state.entries.map((entry) => entry.userId),
        [1, 2],
      );
    });

    test('loadMore thất bại giữ nguyên kết quả hiện tại', () async {
      repository.searchHandler = (query, period, subjectId, after) async {
        if (after == null) {
          return _page(
            entries: [_entry(userId: 1)],
            after: 'cursor-001',
          );
        }

        throw Exception('load more failed');
      };

      cubit.updateQuery('Hiếu');
      await cubit.searchNow();

      await cubit.loadMore();

      expect(cubit.state.entries, hasLength(1));
      expect(cubit.state.entries.single.userId, 1);
      expect(cubit.state.isLoadingMore, isFalse);
      expect(cubit.state.loadMoreError.toString(), contains('load more failed'));
    });

    test('retry sau lỗi loadMore tiếp tục tải trang kế tiếp', () async {
      var loadMoreAttempts = 0;

      repository.searchHandler = (query, period, subjectId, after) async {
        if (after == null) {
          return _page(
            entries: [_entry(userId: 1)],
            after: 'cursor-001',
          );
        }

        loadMoreAttempts++;

        if (loadMoreAttempts == 1) {
          throw Exception('temporary load more error');
        }

        return _page(
          entries: [_entry(userId: 2, rank: 2)],
        );
      };

      cubit.updateQuery('Hiếu');
      await cubit.searchNow();

      await cubit.loadMore();

      expect(cubit.state.entries, hasLength(1));
      expect(cubit.state.loadMoreError, isNotNull);

      await cubit.retry();

      expect(loadMoreAttempts, 2);
      expect(cubit.state.entries, hasLength(2));
      expect(cubit.state.loadMoreError, isNull);
      expect(cubit.state.isLoadingMore, isFalse);
    });

    test('clear xóa kết quả và hủy debounce đang chờ', () async {
      repository.searchHandler = (query, period, subjectId, after) async {
        return _page(entries: [_entry()]);
      };

      cubit.updateQuery('Hiếu');
      cubit.clear();

      await Future<void>.delayed(const Duration(milliseconds: 450));

      expect(repository.calls, isEmpty);
      expect(cubit.state.query, isEmpty);
      expect(cubit.state.entries, isEmpty);
      expect(cubit.state.after, isNull);
      expect(cubit.state.status, LeaderboardSearchStatus.idle);
    });
  });
}
