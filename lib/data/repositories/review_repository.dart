import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_endpoints.dart';
import '../../core/utils/json_utils.dart';
import '../models/cursor_page.dart';
import '../models/review_models.dart';

class ReviewRepository {
  final ApiClient _api;

  ReviewRepository(this._api);
  Future<CursorPage<ReviewSession>> reviewable({
    String? after,
    int limit = AppConfig.defaultPageSize,
  }) => _api.get<CursorPage<ReviewSession>>(
    ApiEndpoints.lecturerReviewable,
    query: {'after': after, 'limit': limit},
    parser: ReviewSession.pageFromJson,
  );

  Future<ReviewDetail> detail(int sessionId) => _api.get<ReviewDetail>(
    ApiEndpoints.lecturerSession(sessionId),
    parser: (d) => ReviewDetail.fromJson(J.asMap(d) ?? const {}),
  );
  Future<void> approve(List<int> questionIds) => _api.postVoid(
    ApiEndpoints.lecturerApprove,
    body: {'question_ids': questionIds},
  );
  Future<void> reject(
    List<int> questionIds, {
    required RejectionCode code,
    String? reason,
  }) => _api.postVoid(
    ApiEndpoints.lecturerReject,
    body: {
      'question_ids': questionIds,
      'rejection_code': code.apiValue,
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    },
  );
  Future<void> complete(int sessionId) =>
      _api.postVoid(ApiEndpoints.lecturerCompleteReview(sessionId));
}
