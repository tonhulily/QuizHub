import 'package:equatable/equatable.dart';

import '../../core/utils/json_utils.dart';

enum BadgeTier {
  bronze('Đồng'),
  silver('Bạc'),
  gold('Vàng'),
  platinum('Bạch kim');

  final String label;
  const BadgeTier(this.label);

  static BadgeTier parse(dynamic v) => switch (J.asString(v)?.toUpperCase()) {
    'SILVER' => silver,
    'GOLD' => gold,
    'PLATINUM' => platinum,
    _ => bronze,
  };
}

class BadgeItem extends Equatable {
  final int badgeId;
  final String name;
  final String description;
  final BadgeTier tier;
  final String? iconUrl;
  final DateTime? earnedAt;
  final bool active;

  const BadgeItem({
    required this.badgeId,
    required this.name,
    this.description = '',
    this.tier = BadgeTier.bronze,
    this.iconUrl,
    this.earnedAt,
    this.active = true,
  });

  String? get imageUrl {
    final u = iconUrl;
    if (u == null) return null;
    final uri = Uri.tryParse(u);
    return uri != null && uri.hasScheme && uri.host.isNotEmpty ? u : null;
  }

  factory BadgeItem.fromJson(Map<String, dynamic> json) => BadgeItem(
    badgeId: J.intOr(json['badge_id']),
    name: J.stringOr(json['name']),
    description: J.stringOr(json['description']),
    tier: BadgeTier.parse(json['badge_tier']),
    iconUrl: J.asString(json['icon_url']),
    earnedAt: J.asDate(json['earned_at']),
    active: J.asBool(json['active'], true),
  );

  @override
  List<Object?> get props => [
    badgeId,
    name,
    description,
    tier,
    iconUrl,
    earnedAt,
    active,
  ];
}