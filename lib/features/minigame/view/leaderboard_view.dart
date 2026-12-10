import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_icons.dart';
import '../../../core/widgets/fb_widgets.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/game_models.dart';
import '../../../data/models/subject_model.dart';
import '../../../data/repositories/game_repository.dart';
import '../../../data/repositories/subject_repository.dart';
import '../../../di/locator.dart';
import '../../question_bank/cubit/load_cubit.dart';
import '../../question_bank/widgets/qbank_widgets.dart';
import '../cubit/leaderboard_search_cubit.dart';

/// Bảng xếp hạng vinh danh (`GET /games/leaderboard`): cả học kỳ hoặc theo
/// từng môn đang học.
class LeaderboardView extends StatefulWidget {
  const LeaderboardView({super.key});

  @override
  State<LeaderboardView> createState() => _LeaderboardViewState();
}

class _LeaderboardViewState extends State<LeaderboardView> {
  LeaderboardPeriod _period = LeaderboardPeriod.semester;
  SubjectModel? _subject;

  late final LeaderboardSearchCubit _searchCubit = LeaderboardSearchCubit(
    getIt<GameRepository>(),
  );

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _searchScrollController = ScrollController();

  late final LoadCubit<Leaderboard> _board = LoadCubit(
    () => getIt<GameRepository>().leaderboard(
      period: _period,
      subjectId: _subject?.subjectId,
    ),
  )..load();

  late final LoadCubit<List<SubjectModel>> _subjects = LoadCubit(
    () => getIt<SubjectRepository>().enrolled(currentSemester: true),
  )..load();

  @override
  void initState() {
    super.initState();

    _searchScrollController.addListener(_onSearchScroll);
  }

  void _onSearchScroll() {
    if (!_searchScrollController.hasClients) return;

    if (_searchScrollController.position.extentAfter < 300) {
      _searchCubit.loadMore();
    }
  }

  void _resetSearchScroll() {
    if (!_searchScrollController.hasClients) return;

    _searchScrollController.jumpTo(0);
  }

  void _onSearchChanged(String query) {
    _resetSearchScroll();
    _searchCubit.updateQuery(query);
  }

  @override
  void dispose() {
    _searchScrollController
      ..removeListener(_onSearchScroll)
      ..dispose();

    _searchController.dispose();

    _searchCubit.close();
    _board.close();
    _subjects.close();

    super.dispose();
  }

  void _setPeriod(LeaderboardPeriod p) {
    if (p == _period) return;

    _resetSearchScroll();
    setState(() {
      _period = p;
      // Xếp hạng theo môn bắt buộc có subject_id: mặc định môn đầu tiên
      if (p == LeaderboardPeriod.subject && _subject == null) {
        _subject = _subjects.state.data?.firstOrNull;
      }
    });

    _searchCubit.updateScope(period: _period, subjectId: _subject?.subjectId);

    if (p == LeaderboardPeriod.subject && _subject == null) return;

    _board.load();
  }

  /// Danh sách môn tải xong (kể cả sau "Thử lại") khi đang ở tab Theo môn mà
  /// chưa chọn môn: chọn môn đầu tiên rồi tải bảng.
  void _onSubjectsChanged(LoadState<List<SubjectModel>> state) {
    if (_period != LeaderboardPeriod.subject || _subject != null) return;

    final first = state.data?.firstOrNull;
    if (state.status != LoadStatus.loaded || first == null) return;

    _resetSearchScroll();
    setState(() => _subject = first);

    _searchCubit.updateScope(period: _period, subjectId: first.subjectId);

    _board.load();
  }

  void _setSubject(SubjectModel s) {
    if (s == _subject) return;

    _resetSearchScroll();
    setState(() => _subject = s);

    _searchCubit.updateScope(period: _period, subjectId: s.subjectId);

    _board.load();
  }

  Widget _searchContent(LeaderboardSearchState state) {
    // Từ khóa chưa đạt độ dài hợp lệ: không gọi API, không báo lỗi.
    if (!state.isQueryValid) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 100),
          Center(
            child: Text(
              'Nhập từ 2 đến 100 ký tự để tìm kiếm.',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    }

    switch (state.status) {
      case LeaderboardSearchStatus.idle:
        return const Center(child: Text('Đang chuẩn bị tìm kiếm...'));

      case LeaderboardSearchStatus.loading:
        return const LoadingView();

      case LeaderboardSearchStatus.failure:
        return ErrorView(error: state.error, onRetry: _searchCubit.retry);

      case LeaderboardSearchStatus.success:
        if (state.entries.isEmpty) {
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: const [
              SizedBox(height: 100),
              EmptyView(
                icon: AppIcons.leaderboard,
                title: 'Không tìm thấy trong bảng xếp hạng',
                message: 'Thử tìm bằng tên hoặc mã số sinh viên khác.',
                compact: true,
              ),
            ],
          );
        }

        return RefreshIndicator(
          onRefresh: _searchCubit.searchNow,
          child: ListView.builder(
            controller: _searchScrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 24),
            itemCount:
                state.entries.length +
                (state.hasMore || state.loadMoreError != null ? 1 : 0),
            itemBuilder: (context, index) {
              if (index < state.entries.length) {
                return _EntryTile(entry: state.entries[index]);
              }

              if (state.loadMoreError != null) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: TextButton(
                      onPressed: _searchCubit.retry,
                      child: const Text('Không tải được thêm. Thử lại'),
                    ),
                  ),
                );
              }

              if (state.isLoadingMore) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                );
              }

              return const SizedBox(height: 16);
            },
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bySubject = _period == LeaderboardPeriod.subject;
    return Scaffold(
      backgroundColor: AppColors.backgroundSecondary,
      appBar: AppBar(title: const Text('Bảng xếp hạng')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: AppColors.white,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<LeaderboardPeriod>(
                  showSelectedIcon: false,
                  segments: [
                    for (final p in LeaderboardPeriod.values)
                      ButtonSegment(value: p, label: Text(p.label)),
                  ],
                  selected: {_period},
                  onSelectionChanged: (v) => _setPeriod(v.first),
                ),
                if (bySubject)
                  BlocBuilder<
                    LoadCubit<List<SubjectModel>>,
                    LoadState<List<SubjectModel>>
                  >(
                    bloc: _subjects,
                    builder: (context, state) {
                      final list = state.data ?? const <SubjectModel>[];
                      if (list.isEmpty) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final s in list)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Text(
                                      s.code.isEmpty ? s.name : s.code,
                                    ),
                                    tooltip: s.name,
                                    showCheckmark: false,
                                    selected: s == _subject,
                                    onSelected: (_) => _setSubject(s),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          _SearchField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            onClear: () {
              _searchController.clear();
              _searchCubit.clear();
            },
          ),
          Expanded(
            child: bySubject && _subject == null
                ? BlocConsumer<
                    LoadCubit<List<SubjectModel>>,
                    LoadState<List<SubjectModel>>
                  >(
                    bloc: _subjects,
                    listener: (_, state) => _onSubjectsChanged(state),
                    builder: (context, state) => switch (state.status) {
                      LoadStatus.loading => const LoadingView(),
                      LoadStatus.failure => ErrorView(
                        error: state.error,
                        onRetry: _subjects.load,
                      ),
                      LoadStatus.loaded => const EmptyView(
                        icon: AppIcons.subject,
                        title: 'Chọn một môn học',
                        message:
                            'Bạn cần đăng ký môn để xem xếp hạng theo môn.',
                      ),
                    },
                  )
                : BlocBuilder<LeaderboardSearchCubit, LeaderboardSearchState>(
                    bloc: _searchCubit,
                    builder: (context, searchState) {
                      // Có từ khóa: hiển thị kết quả tìm kiếm.
                      if (searchState.query.trim().isNotEmpty) {
                        return _searchContent(searchState);
                      }

                      // Không có từ khóa: giữ nguyên bảng xếp hạng bình thường.
                      return BlocBuilder<
                        LoadCubit<Leaderboard>,
                        LoadState<Leaderboard>
                      >(
                        bloc: _board,
                        builder: (context, state) => switch (state.status) {
                          LoadStatus.loading => const LoadingView(),
                          LoadStatus.failure => ErrorView(
                            error: state.error,
                            onRetry: _board.load,
                          ),
                          LoadStatus.loaded => RefreshIndicator(
                            onRefresh: () => _board.load(silent: true),
                            child: _BoardList(board: state.data!),
                          ),
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _BoardList extends StatelessWidget {
  final Leaderboard board;
  const _BoardList({required this.board});

  @override
  Widget build(BuildContext context) {
    final me = board.myRank;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (me != null) ...[const SizedBox(height: 8), MyRankCard(rank: me)],
        const SectionGap(),
        if (board.entries.isEmpty)
          const EmptyView(
            icon: AppIcons.leaderboard,
            title: 'Chưa có ai trên bảng xếp hạng',
            message: 'Tham gia đề xuất câu hỏi và minigame để tích điểm.',
            compact: true,
          )
        else
          FlatSection(
            padding: EdgeInsets.zero,
            child: Column(
              children: [for (final e in board.entries) _EntryTile(entry: e)],
            ),
          ),
      ],
    );
  }
}

/// Thẻ thứ hạng của tôi (dùng chung với màn Minigame).
class MyRankCard extends StatelessWidget {
  final MyRank rank;
  final VoidCallback? onTap;
  const MyRankCard({super.key, required this.rank, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = rank;
    final onBrand = theme.textTheme.bodySmall?.copyWith(
      color: AppColors.white70,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Material(
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(gradient: AppColors.brandGradient),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  UserAvatar(
                    avatarUrl: r.avatarUrl,
                    frameUrl: r.frameUrl,
                    name: r.fullName,
                    size: 52,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Thứ hạng của bạn', style: onBrand),
                        const SizedBox(height: 2),
                        Text(
                          r.ranked ? '#${r.rank}' : 'Chưa xếp hạng',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: AppColors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (r.ranked && r.topPercent != null)
                          Text(
                            'Top ${formatPoints(r.topPercent!)}% · '
                            '${r.totalParticipants} người',
                            style: onBrand,
                          ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatPoints(r.totalPoints),
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: AppColors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text('điểm', style: onBrand),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  final LeaderboardEntry entry;
  const _EntryTile({required this.entry});

  static const _medals = [
    AppColors.goldGradientStart,
    AppColors.neutral400,
    AppColors.warningDark,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = entry;
    final medal = e.rank >= 1 && e.rank <= 3 ? _medals[e.rank - 1] : null;
    return Container(
      color: e.isCurrentUser ? AppColors.primary50 : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: medal != null
                ? Icon(AppIcons.trophy, color: medal, size: 24)
                : Text(
                    '${e.rank}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          UserAvatar(
            avatarUrl: e.avatarUrl,
            frameUrl: e.frameUrl,
            name: e.fullName,
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.isCurrentUser ? '${e.fullName} (bạn)' : e.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (e.userCode != null)
                  Text(
                    e.userCode!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          QbankChip(
            label: formatPoints(e.totalPoints),
            icon: AppIcons.points,
            color: AppColors.warningDark,
            background: AppColors.warningLight,
          ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const _SearchField({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.white,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Tìm theo tên hoặc MSSV',
          prefixIcon: const Icon(AppIcons.search),
          suffixIcon: ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, child) {
              if (value.text.isEmpty) return const SizedBox.shrink();

              return IconButton(
                tooltip: 'Xóa tìm kiếm',
                icon: const Icon(AppIcons.close),
                onPressed: onClear,
              );
            },
          ),
          filled: true,
          fillColor: AppColors.backgroundSecondary,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: const BorderSide(color: AppColors.primary600),
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
        ),
      ),
    );
  }
}
