import 'alert_type.dart';

class Subscription {
  const Subscription({
    required this.fighterId,
    required this.fighterName,
    required this.alerts,
    required this.updatedAt,
  });

  final String fighterId;

  /// 오프라인에서도 목록을 그릴 수 있게 이름을 같이 저장
  final String fighterName;
  final Set<AlertType> alerts;
  final DateTime updatedAt;

  List<AlertType> get orderedAlerts => AlertType.inDisplayOrder(alerts);

  Map<String, dynamic> toJson() => <String, dynamic>{
        'fighterId': fighterId,
        'fighterName': fighterName,
        'alerts': AlertType.codesOf(alerts),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  factory Subscription.fromJson(Map<String, dynamic> json) => Subscription(
        fighterId: json['fighterId'] as String,
        fighterName: json['fighterName'] as String? ?? '',
        alerts:
            AlertType.setFromCodes(json['alerts'] as List<dynamic>? ?? const []),
        updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
            DateTime.now(),
      );
}
