import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/network/api_client.dart';
import '../core/network/session_events.dart';
import '../core/firebase/firebase_installation_service.dart';
import '../core/services/device_service.dart';
import '../core/firebase/firebase_fid_sync_service.dart';
import '../core/firebase/firebase_messaging_service.dart';
import '../core/firebase/firebase_messaging_gateway.dart';
import '../core/services/post_events.dart';
import '../core/services/social_events.dart';
import '../core/services/chat_realtime.dart';
import '../core/services/blocked_users.dart';
import '../core/config/app_config.dart';
import '../core/storage/credential_storage.dart';
import '../core/storage/local_storage.dart';
import '../core/storage/token_storage.dart';
import '../data/repositories/ai_repository.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/chat_repository.dart';
import '../data/repositories/comment_repository.dart';
import '../data/repositories/exam_repository.dart';
import '../data/repositories/class_repository.dart';
import '../data/repositories/review_repository.dart';
import '../data/repositories/feed_repository.dart';
import '../data/repositories/friend_repository.dart';
import '../data/repositories/game_repository.dart';
import '../data/repositories/media_repository.dart';
import '../data/repositories/post_repository.dart';
import '../data/repositories/like_state_store.dart';
import '../data/repositories/badge_repository.dart';
import '../data/repositories/question_report_store.dart';
import '../data/repositories/question_bank_repository.dart';
import '../data/repositories/reaction_repository.dart';
import '../data/repositories/report_repository.dart';
import '../data/repositories/search_repository.dart';
import '../data/repositories/notification_repository.dart';
import '../data/repositories/push_settings_repository.dart';
import '../data/repositories/subject_repository.dart';
import '../data/repositories/user_directory.dart';
import '../data/repositories/submission_repository.dart';
import '../data/repositories/user_repository.dart';
import '../data/repositories/user_search_repository.dart';

final GetIt getIt = GetIt.instance;

/// Đăng ký toàn bộ dependency. Gọi 1 lần trong `main()`.
///
/// Quy ước: module mới chỉ cần thêm `registerLazySingleton` repository của
/// mình ở khối "Repositories" - KHÔNG sửa tầng core.
Future<void> setupLocator({
  TokenStorage? tokenStorage,
  CredentialStorage? credentialStorage,
  HttpClientAdapter? httpAdapter,
  ChatRealtime? chatRealtime,
  String blockStorageScope = 'server',
  String? apiBaseUrl,
  String? chatWebSocketUrl,
  SharedPreferences? preferences,
  bool firebaseMessagingEnabled = true,
}) async {
  // ---- Storage ----
  final prefs = preferences ?? await SharedPreferences.getInstance();
  getIt.registerSingleton<LocalStorage>(LocalStorage(prefs));

  final tokens = tokenStorage ?? TokenStorage();
  await tokens.load();
  getIt.registerSingleton<TokenStorage>(tokens);
  getIt.registerSingleton<CredentialStorage>(
    credentialStorage ?? CredentialStorage(),
  );

  // ---- Core services ----
  getIt.registerSingleton<SessionEvents>(SessionEvents());
  getIt.registerSingleton<PostEvents>(PostEvents());
  getIt.registerSingleton<SocialEvents>(SocialEvents());
  getIt.registerLazySingleton<BlockedUsers>(
    () => BlockedUsers(
      getIt<LocalStorage>(),
      scope: '$blockStorageScope:${apiBaseUrl ?? AppConfig.apiBaseUrl}',
    ),
    dispose: (value) => value.dispose(),
  );
  getIt.registerLazySingleton<DeviceService>(
    () => DeviceService(getIt<LocalStorage>()),
  );
  getIt.registerLazySingleton<FirebaseInstallationService>(
    () => FirebaseInstallationService(),
  );
  getIt.registerLazySingleton<FirebaseFidSyncService>(
    () => FirebaseFidSyncService(
      getIt<ApiClient>(),
      getIt<TokenStorage>(),
      getIt<FirebaseInstallationService>(),
    ),
    dispose: (value) => value.dispose(),
  );
  getIt.registerLazySingleton<FirebaseMessagingService>(
    () => FirebaseMessagingService(
      messaging: firebaseMessagingEnabled
          ? null
          : DisabledFirebaseMessagingGateway(),
    ),
    dispose: (value) => value.dispose(),
  );
  getIt.registerLazySingleton<ApiClient>(
    () => ApiClient(
      tokens: getIt<TokenStorage>(),
      events: getIt<SessionEvents>(),
      baseUrl: apiBaseUrl,
      // ignore: invalid_use_of_visible_for_testing_member
      adapter: httpAdapter,
    ),
  );

  // ---- Repositories ----
  getIt.registerLazySingleton<ChatRealtime>(
    () =>
        chatRealtime ??
        StompChatRealtime(
          getIt<ApiClient>(),
          getIt<TokenStorage>(),
          getIt<SessionEvents>(),
          url: chatWebSocketUrl ?? AppConfig.wsUrl,
        ),
    dispose: (value) => value.dispose(),
  );
  getIt.registerLazySingleton<ChatRepository>(
    () => ChatRepository(getIt<ApiClient>(), blocks: getIt<BlockedUsers>()),
  );
  getIt.registerLazySingleton<AuthRepository>(
    () => AuthRepository(
      getIt<ApiClient>(),
      getIt<TokenStorage>(),
      getIt<LocalStorage>(),
      getIt<DeviceService>(),
      getIt<CredentialStorage>(),
      getIt<FirebaseInstallationService>(),
    ),
  );
  getIt.registerLazySingleton<UserRepository>(
    () => UserRepository(
      getIt<ApiClient>(),
      getIt<LocalStorage>(),
      getIt<CredentialStorage>(),
      blocks: getIt<BlockedUsers>(),
    ),
  );
  getIt.registerLazySingleton<PostRepository>(
    () => PostRepository(
      getIt<ApiClient>(),
      getIt<LocalStorage>(),
      blocks: getIt<BlockedUsers>(),
    ),
  );
  getIt.registerLazySingleton<CommentRepository>(
    () => CommentRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<ReactionRepository>(
    () => ReactionRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<MediaRepository>(
    () => MediaRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<ReportRepository>(
    () => ReportRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<FriendRepository>(
    () => FriendRepository(getIt<ApiClient>(), blocks: getIt<BlockedUsers>()),
  );
  getIt.registerLazySingleton<UserSearchRepository>(
    () => UserSearchRepository(
      getIt<ApiClient>(),
      getIt<FriendRepository>(),
      blocks: getIt<BlockedUsers>(),
    ),
  );
  getIt.registerLazySingleton<SearchRepository>(
    () => SearchRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<NotificationRepository>(
    () => NotificationRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<PushSettingsRepository>(
    () => PushSettingsRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<FeedRepository>(
    () => FeedRepository(
      getIt<ApiClient>(),
      getIt<LocalStorage>(),
      blocks: getIt<BlockedUsers>(),
    ),
  );

  // ---- Ngân hàng câu hỏi + Đề thi + AI (docs/qbank/API_CONTRACT.md) ----
  getIt.registerLazySingleton<SubjectRepository>(
    () => SubjectRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<SubmissionRepository>(
    () => SubmissionRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<QuestionBankRepository>(
    () => QuestionBankRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<ReviewRepository>(
    () => ReviewRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<ClassRepository>(
    () => ClassRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<BadgeRepository>(
    () => BadgeRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<ExamRepository>(
    () => ExamRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<AiRepository>(
    () => AiRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<GameRepository>(
    () => GameRepository(getIt<ApiClient>()),
  );
  getIt.registerLazySingleton<UserDirectory>(
    () => UserDirectory(getIt<UserRepository>()),
  );
  getIt.registerLazySingleton<QuestionReportStore>(
    () => QuestionReportStore(getIt<LocalStorage>()),
  );
  getIt.registerLazySingleton<LikeStateStore>(
    () => LikeStateStore(getIt<LocalStorage>()),
  );
}
