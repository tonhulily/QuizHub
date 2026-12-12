import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/design_system/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../core/notifications/local_notifier.dart';
import '../../core/notifications/notification_realtime.dart';
import '../../core/notifications/notification_watcher.dart';
import '../../core/storage/token_storage.dart';
import '../../core/router/app_routes.dart';
import '../../core/firebase/firebase_messaging_service.dart';
import '../../core/widgets/fb_widgets.dart';
import '../../core/widgets/state_views.dart';
import '../../data/repositories/friend_repository.dart';
import '../../data/repositories/notification_repository.dart';
import '../../di/locator.dart';
import '../home/home_tab.dart';
import '../menu/menu_tab.dart';
import '../notifications/cubit/notification_cubit.dart';
import '../notifications/cubit/notification_state.dart';
import '../notifications/navigation/notification_navigator.dart';
import '../notifications/view/notifications_tab.dart';
import '../question_bank/view/question_bank_tab.dart';
import 'scroll_hide.dart';
import '../friends/view/friends_tab.dart';
import '../../core/design_system/app_icons.dart';

/// Định nghĩa 1 tab của shell. Module khác chỉ cần thay `builder` của tab
/// tương ứng bằng màn hình thật (không đụng phần còn lại của shell).
class ShellTab {
  /// Tên tab (tooltip / accessibility)
  final String label;

  /// Tiêu đề hiện trên header. `null` = hiện wordmark QuizHub (tab Trang chủ).
  final String? title;
  final IconData icon;
  final IconData activeIcon;
  final WidgetBuilder builder;

  /// Hiện nút "+" (tạo bài viết) trên header của tab này.
  final bool showCreate;

  const ShellTab({
    required this.label,
    this.title,
    required this.icon,
    required this.activeIcon,
    required this.builder,
    this.showCreate = false,
  });
}

/// Khung điều hướng chính theo bố cục Facebook:
/// header (tiêu đề + nút Tìm kiếm / Nhắn tin) + thanh tab icon phía trên.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  /// Danh sách tab. Thay `PlaceholderTab` bằng màn hình thật khi tích hợp.
  static final List<ShellTab> tabs = [
    ShellTab(
      label: 'Trang chủ',
      icon: AppIcons.home,
      activeIcon: AppIcons.homeActive,
      showCreate: true,
      builder: (_) => const HomeTab(),
    ),
    ShellTab(
      label: 'Bạn bè',
      title: 'Bạn bè',
      icon: AppIcons.friends,
      activeIcon: AppIcons.friendsActive,
      builder: (_) => const FriendsTab(),
    ),
    ShellTab(
      label: 'Ngân hàng đề',
      title: 'Ngân hàng đề',
      icon: AppIcons.quiz,
      activeIcon: AppIcons.quizActive,
      builder: (_) => const QuestionBankTab(),
    ),
    ShellTab(
      label: 'Thông báo',
      title: 'Thông báo',
      icon: AppIcons.notifications,
      activeIcon: AppIcons.notificationsActive,
      builder: (_) => const NotificationsTab(),
    ),
    ShellTab(
      label: 'Menu',
      title: 'Menu',
      icon: AppIcons.menu,
      activeIcon: AppIcons.menuActive,
      builder: (_) => const MenuTab(),
    ),
  ];

  @override
  State<MainShell> createState() => MainShellState();
}

class MainShellState extends State<MainShell>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  bool _loadingBlocks = true;

  StreamSubscription<void>? _foregroundPushSubscription;

  void _listenToForegroundPush(NotificationCubit cubit) {
    if (!getIt.isRegistered<FirebaseMessagingService>()) return;

    final messagingService = getIt<FirebaseMessagingService>();

    _foregroundPushSubscription = messagingService.foregroundEvents.listen((_) {
      if (cubit.isClosed) return;

      unawaited(cubit.onPushReceived());
    });
  }

  NotificationWatcher? _watcher;
  NotificationRealtime? _realtime;

  void _startLocalNotifications(NotificationCubit cubit) {
    if (!getIt.isRegistered<LocalNotifier>()) return;

    final watcher = _watcher = NotificationWatcher(
      getIt<NotificationRepository>(),
      getIt<LocalNotifier>(),
      onNew: () {
        if (!cubit.isClosed) unawaited(cubit.onPushReceived());
      },
    );
    getIt<LocalNotifier>().onTap = (id) {
      final notification = watcher.find(id);
      if (!mounted || cubit.isClosed || notification == null) return;
      unawaited(cubit.markAsRead(notification));
      unawaited(NotificationNavigator.open(context, notification));
    };
    unawaited(watcher.sync());
    _realtime = NotificationRealtime(
      getIt<ApiClient>(),
      getIt<TokenStorage>(),
      onChanged: () => unawaited(watcher.sync()),
    )..connect();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_realtime?.connect());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadBlocks());
  }

  Future<void> _loadBlocks() async {
    // Chạy cả sau đăng nhập mới, trước khi dựng feed/cache của tài khoản này.
    try {
      if (getIt.isRegistered<FriendRepository>()) {
        await getIt<FriendRepository>().blockedIds().timeout(
          const Duration(seconds: 6),
        );
      }
    } on ApiException {
      // Mất mạng: vẫn lọc theo danh sách chặn cục bộ của tài khoản.
    } on TimeoutException {
      // Không giữ màn hình chờ khi server phản hồi chậm.
    }
    if (mounted) setState(() => _loadingBlocks = false);
  }

  late final TabController _controller = TabController(
    length: MainShell.tabs.length,
    vsync: this,
  )..addListener(_onTabChanged);

  // Tab chỉ được dựng khi mở lần đầu, sau đó giữ nguyên trạng thái
  late final List<bool> _built = List.filled(MainShell.tabs.length, false)
    ..[0] = true;
  final ScrollHideController _bars = ScrollHideController();

  int get _index => _controller.index;

  void _onTabChanged() {
    if (_controller.indexIsChanging) return;
    _bars.reset();
    setState(() => _built[_controller.index] = true);
  }

  /// Chuyển sang tab thứ [i] (các màn khác gọi qua
  /// `context.findAncestorStateOfType<MainShellState>()?.select(i)`).
  void select(int i) => _select(i);

  void _select(int i) {
    if (i == _index) return;
    _controller.animateTo(i, duration: Duration.zero);
    _bars.reset();
    setState(() => _built[i] = true);
  }

  @override
  void dispose() {
    _foregroundPushSubscription?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (_watcher != null) {
      _realtime?.stop();
      _watcher!.stop();
      final notifier = getIt<LocalNotifier>()..onTap = null;
      unawaited(notifier.cancelAll());
    }
    _controller.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    await Navigator.of(context).pushNamed(AppRoutes.createPost);
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider<NotificationCubit>(
      create: (_) {
        final cubit = NotificationCubit(getIt())..load();

        // Lắng nghe push foreground và đồng bộ unread count.
        _listenToForegroundPush(cubit);
        _startLocalNotifications(cubit);

        return cubit;
      },
      child: Builder(
        builder: (context) {
          if (_loadingBlocks) {
            return const Scaffold(body: LoadingView());
          }

          final tabs = MainShell.tabs;
          final current = tabs[_index];

          return PopScope(
            // Back ở tab khác -> về tab Trang chủ trước, rồi mới thoát app
            canPop: _index == 0,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _select(0);
            },
            child: Scaffold(
              backgroundColor: AppColors.white,
              body: AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle.dark,
                child: SafeArea(
                  bottom: false,
                  child: Column(
                    children: [
                      CollapsibleBars(
                        controller: _bars,
                        child: Column(
                          children: [
                            _Header(tab: current, onCreate: _create),
                            _TabStrip(
                              controller: _controller,
                              tabs: tabs,
                              onTap: _select,
                            ),
                          ],
                        ),
                      ),

                      Expanded(
                        child: ScrollHideArea(
                          controller: _bars,
                          child: ColoredBox(
                            color: AppColors.backgroundSecondary,
                            child: IndexedStack(
                              index: _index,
                              children: [
                                for (var i = 0; i < tabs.length; i++)
                                  _built[i]
                                      ? tabs[i].builder(context)
                                      : const SizedBox.shrink(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Hàng trên cùng: wordmark / tiêu đề tab + các nút tròn.
class _Header extends StatelessWidget {
  final ShellTab tab;
  final VoidCallback onCreate;

  const _Header({required this.tab, required this.onCreate});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: AppColors.white,
      height: 52,
      padding: const EdgeInsets.only(left: 16, right: 12),
      child: Row(
        children: [
          Expanded(
            child: tab.title == null
                ? Text(
                    'QuizHub',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: AppColors.primary600,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                    ),
                  )
                : Text(
                    tab.title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ),
          // Chỉ icon (không vòng tròn nền), cỡ lớn như Facebook
          if (tab.showCreate)
            HeaderIconButton(
              icon: AppIcons.add,
              tooltip: 'Tạo bài viết',
              onTap: onCreate,
            ),
          HeaderIconButton(
            icon: AppIcons.search,
            tooltip: 'Tìm kiếm',
            onTap: () =>
                Navigator.of(context).pushNamed(AppRoutes.searchGlobal),
          ),
          HeaderIconButton(
            icon: AppIcons.messenger,
            tooltip: 'Tin nhắn',
            onTap: () =>
                Navigator.of(context).pushNamed(AppRoutes.conversations),
          ),
        ],
      ),
    );
  }
}

/// Thanh tab chỉ có icon, gạch chân màu thương hiệu dưới tab đang chọn.
class _TabStrip extends StatelessWidget {
  final TabController controller;
  final List<ShellTab> tabs;
  final ValueChanged<int> onTap;

  const _TabStrip({
    required this.controller,
    required this.tabs,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<NotificationCubit, NotificationState>(
      buildWhen: (previous, current) =>
          previous.unreadCount != current.unreadCount,
      builder: (context, state) {
        final hasUnread = state.unreadCount > 0;

        return Container(
          decoration: const BoxDecoration(
            color: AppColors.white,
            border: Border(bottom: BorderSide(color: AppColors.borderLight)),
          ),
          child: TabBar(
            controller: controller,
            onTap: onTap,
            dividerColor: AppColors.transparent,
            indicatorColor: AppColors.primary600,
            indicatorWeight: 3,
            indicatorSize: TabBarIndicatorSize.tab,
            labelColor: AppColors.primary600,
            unselectedLabelColor: AppColors.textSecondary,
            splashFactory: NoSplash.splashFactory,
            overlayColor: const WidgetStatePropertyAll(AppColors.transparent),
            tabs: [
              for (var i = 0; i < tabs.length; i++)
                Tab(
                  height: 46,
                  iconMargin: EdgeInsets.zero,
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(
                        controller.index == i
                            ? tabs[i].activeIcon
                            : tabs[i].icon,
                        size: 30,
                      ),

                      if (tabs[i].label == 'Thông báo' && hasUnread)
                        Positioned(
                          right: -3,
                          top: -2,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: Colors.red,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.white,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
