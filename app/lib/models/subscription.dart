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

  List<AlertType> get orderedAlerts =>
      AlertType.values.where(alerts.contains).toList();

  Map<String, dynamic> toJson() => <String, dynamic>{
        'fighterId': fighterId,
        'fighterName': fighterName,
        'alerts': AlertType.codesOf(alerts),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  factory Subscription.fromJson(Map<String, dynamic> j) => Subscription(
        fighterId: j['fighterId'] as String,
        fighterName: j['fighterName'] as String? ?? '',
        alerts: AlertType.setFromCodes(j['alerts'] as List<dynamic>? ?? const []),
        updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? '') ??
            DateTime.now(),
      );
}
