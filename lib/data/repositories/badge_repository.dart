import '../../core/network/api_client.dart';
import '../../core/network/api_endpoints.dart';
import '../../core/utils/json_utils.dart';
import '../models/badge_models.dart';

class BadgeRepository {
  final ApiClient _api;

  BadgeRepository(this._api);

  Future<List<BadgeItem>> mine() => _api.get<List<BadgeItem>>(
    ApiEndpoints.badgesMe,
    parser: (d) => J.list(d, BadgeItem.fromJson),
  );

  Future<List<BadgeItem>> ofUser(int userId) => _api.get<List<BadgeItem>>(
    ApiEndpoints.badgesOfUser(userId),
    parser: (d) => J.list(d, BadgeItem.fromJson),
  );

  Future<List<BadgeItem>> catalog() => _api.get<List<BadgeItem>>(
    ApiEndpoints.badgesCatalog,
    parser: (d) => J.list(d, BadgeItem.fromJson),
  );
}