class SubscriptionEntity {
  final bool isVip;
  final String planName;
  final String priceFormatted;
  final String renewsOn;
  final String memberId;

  const SubscriptionEntity({
    required this.isVip,
    required this.planName,
    required this.priceFormatted,
    required this.renewsOn,
    required this.memberId,
  });

  SubscriptionEntity copyWith({
    bool? isVip,
    String? planName,
    String? priceFormatted,
    String? renewsOn,
    String? memberId,
  }) {
    return SubscriptionEntity(
      isVip: isVip ?? this.isVip,
      planName: planName ?? this.planName,
      priceFormatted: priceFormatted ?? this.priceFormatted,
      renewsOn: renewsOn ?? this.renewsOn,
      memberId: memberId ?? this.memberId,
    );
  }
}
