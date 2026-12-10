import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/models/game_models.dart';
import '../../../data/repositories/game_repository.dart';

enum LeaderboardSearchStatus { idle, loading, success, failure }

class LeaderboardSearchState extends Equatable {
  final String query;
  final LeaderboardPeriod period;
  final int? subjectId;

  final List<LeaderboardEntry> entries;
  final String? after;

  final LeaderboardSearchStatus status;
  final bool isLoadingMore;

  final Object? error;
  final Object? loadMoreError;

  const LeaderboardSearchState({
    this.query = '',
    this.period = LeaderboardPeriod.semester,
    this.subjectId,
    this.entries = const [],
    this.after,
    this.status = LeaderboardSearchStatus.idle,
    this.isLoadingMore = false,
    this.error,
    this.loadMoreError,
  });

  bool get hasMore => after != null && after!.isNotEmpty;

  bool get isQueryValid {
    final length = query.trim().length;
    return length >= 2 && length <= 100;
  }

  LeaderboardSearchState copyWith({
    String? query,
    LeaderboardPeriod? period,
    int? subjectId,
    bool clearSubjectId = false,
    List<LeaderboardEntry>? entries,
    String? after,
    bool clearAfter = false,
    LeaderboardSearchStatus? status,
    bool? isLoadingMore,
    Object? error,
    bool clearError = false,
    Object? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return LeaderboardSearchState(
      query: query ?? this.query,
      period: period ?? this.period,
      subjectId: clearSubjectId ? null : subjectId ?? this.subjectId,
      entries: entries ?? this.entries,
      after: clearAfter ? null : after ?? this.after,
      status: status ?? this.status,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      error: clearError ? null : error ?? this.error,
      loadMoreError: clearLoadMoreError
          ? null
          : loadMoreError ?? this.loadMoreError,
    );
  }

  @override
  List<Object?> get props => [
    query,
    period,
    subjectId,
    entries,
    after,
    status,
    isLoadingMore,
    error,
    loadMoreError,
  ];
}

class LeaderboardSearchCubit extends Cubit<LeaderboardSearchState> {
  final GameRepository _repository;

  static const Duration _debounceDuration = Duration(milliseconds: 400);

  Timer? _debounceTimer;

  // Mỗi lần query hoặc scope thay đổi, requestId tăng.
  // Response chỉ được cập nhật state nếu vẫn thuộc request mới nhất.
  int _requestId = 0;

  LeaderboardSearchCubit(this._repository)
    : super(const LeaderboardSearchState());

  /// Nhận từ khóa mới và debounce trước khi gọi API.
  void updateQuery(String query) {
    _debounceTimer?.cancel();
    _requestId++;

    final normalizedQuery = query.trim();

    if (normalizedQuery.length < 2 || normalizedQuery.length > 100) {
      emit(
        state.copyWith(
          query: query,
          entries: const [],
          clearAfter: true,
          status: LeaderboardSearchStatus.idle,
          isLoadingMore: false,
          clearError: true,
          clearLoadMoreError: true,
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        query: query,
        entries: const [],
        clearAfter: true,
        status: LeaderboardSearchStatus.idle,
        isLoadingMore: false,
        clearError: true,
        clearLoadMoreError: true,
      ),
    );

    _debounceTimer = Timer(_debounceDuration, () {
      searchNow();
    });
  }

  /// Thay đổi phạm vi tìm kiếm.
  ///
  /// Khi query hợp lệ, gọi tìm kiếm ngay với scope mới,
  /// không cần chờ debounce thêm 400 ms.
  void updateScope({required LeaderboardPeriod period, int? subjectId}) {
    final scopeChanged = state.period != period || state.subjectId != subjectId;

    if (!scopeChanged) return;

    _debounceTimer?.cancel();

    // Vô hiệu hóa tất cả request thuộc scope cũ.
    _requestId++;

    emit(
      state.copyWith(
        period: period,
        subjectId: subjectId,
        clearSubjectId:
            period == LeaderboardPeriod.semester || subjectId == null,
        entries: const [],
        clearAfter: true,
        status: LeaderboardSearchStatus.idle,
        isLoadingMore: false,
        clearError: true,
        clearLoadMoreError: true,
      ),
    );

    if (state.isQueryValid) {
      searchNow();
    }
  }

  /// Gọi tìm kiếm ngay, không debounce.
  ///
  /// Dùng cho retry và khi scope thay đổi.
  Future<void> searchNow() async {
    _debounceTimer?.cancel();

    final query = state.query.trim();

    if (query.length < 2 || query.length > 100) {
      return;
    }

    if (state.period == LeaderboardPeriod.subject && state.subjectId == null) {
      return;
    }

    final requestId = ++_requestId;

    emit(
      state.copyWith(
        entries: const [],
        clearAfter: true,
        status: LeaderboardSearchStatus.loading,
        isLoadingMore: false,
        clearError: true,
        clearLoadMoreError: true,
      ),
    );

    try {
      final result = await _repository.searchLeaderboard(
        query: query,
        period: state.period,
        subjectId: state.subjectId,
      );

      // Bỏ qua response nếu query/scope đã thay đổi.
      if (isClosed || requestId != _requestId) return;

      emit(
        state.copyWith(
          entries: result.entries,
          after: result.after,
          clearAfter: result.after == null || result.after!.isEmpty,
          status: LeaderboardSearchStatus.success,
          isLoadingMore: false,
          clearError: true,
          clearLoadMoreError: true,
        ),
      );
    } catch (error) {
      if (isClosed || requestId != _requestId) return;

      emit(
        state.copyWith(
          status: LeaderboardSearchStatus.failure,
          error: error,
          isLoadingMore: false,
          clearLoadMoreError: true,
        ),
      );
    }
  }

  /// Tải trang tiếp theo khi người dùng cuộn gần cuối danh sách.
  Future<void> loadMore() async {
    if (state.status != LeaderboardSearchStatus.success ||
        state.isLoadingMore ||
        !state.hasMore ||
        state.loadMoreError != null) {
      return;
    }

    final cursor = state.after;
    if (cursor == null || cursor.isEmpty) return;

    final requestId = _requestId;

    emit(state.copyWith(isLoadingMore: true, clearLoadMoreError: true));

    try {
      final result = await _repository.searchLeaderboard(
        query: state.query.trim(),
        period: state.period,
        subjectId: state.subjectId,
        after: cursor,
      );

      if (isClosed || requestId != _requestId) return;

      // Tránh thêm một người dùng hai lần nếu backend trả dữ liệu trùng.
      final existingUserIds = state.entries.map((e) => e.userId).toSet();
      final newEntries = result.entries
          .where((entry) => existingUserIds.add(entry.userId))
          .toList();

      emit(
        state.copyWith(
          entries: [...state.entries, ...newEntries],
          after: result.after,
          clearAfter: result.after == null || result.after!.isEmpty,
          isLoadingMore: false,
          clearLoadMoreError: true,
        ),
      );
    } catch (error) {
      if (isClosed || requestId != _requestId) return;

      // Giữ nguyên danh sách hiện tại, chỉ ghi nhận lỗi tải thêm.
      emit(state.copyWith(isLoadingMore: false, loadMoreError: error));
    }
  }

  /// Retry:
  /// - Lỗi trang đầu: tìm kiếm lại từ đầu.
  /// - Lỗi tải thêm: thử tải lại trang tiếp theo.
  Future<void> retry() async {
    if (state.loadMoreError != null) {
      emit(state.copyWith(clearLoadMoreError: true));
      await loadMore();
      return;
    }

    await searchNow();
  }

  /// Xóa từ khóa và quay lại bảng xếp hạng thông thường.
  void clear() {
    _debounceTimer?.cancel();
    _requestId++;

    emit(
      state.copyWith(
        query: '',
        entries: const [],
        clearAfter: true,
        status: LeaderboardSearchStatus.idle,
        isLoadingMore: false,
        clearError: true,
        clearLoadMoreError: true,
      ),
    );
  }

  @override
  Future<void> close() {
    _debounceTimer?.cancel();
    _requestId++;
    return super.close();
  }
}
