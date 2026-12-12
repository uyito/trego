/// Plain models for the backend's billing and club endpoints
/// (`/api/billing/*`, `/api/clubs/*`). Field names follow the backend's JSON.
library;

Map<String, dynamic>? _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : null;

/// Plan identifiers the backend accepts in `POST /billing/checkout`.
class PlanIds {
  static const individual = 'INDIVIDUAL_PREMIUM';
  static const club = 'CLUB';
}

class BillingPlan {
  final String plan;
  final String name;
  final int unitAmountCents;
  final String currency;
  final String interval;
  final String ownerType;
  final bool available;

  const BillingPlan({
    required this.plan,
    required this.name,
    required this.unitAmountCents,
    required this.currency,
    required this.interval,
    required this.ownerType,
    required this.available,
  });

  factory BillingPlan.fromJson(Map<String, dynamic> json) => BillingPlan(
        plan: json['plan'] as String? ?? '',
        name: json['name'] as String? ?? '',
        unitAmountCents: (json['unitAmountCents'] as num?)?.toInt() ?? 0,
        currency: json['currency'] as String? ?? 'usd',
        interval: json['interval'] as String? ?? 'month',
        ownerType: json['ownerType'] as String? ?? 'USER',
        available: json['available'] as bool? ?? false,
      );

  /// "$7.99", "$99" — whole amounts drop the cents.
  String get priceLabel => formatPrice(unitAmountCents, currency);

  /// "month" → "/month".
  String get intervalLabel => '/$interval';
}

String formatPrice(int cents, String currency) {
  final symbol =
      currency.toLowerCase() == 'usd' ? r'$' : '${currency.toUpperCase()} ';
  final whole = cents ~/ 100;
  final rest = cents % 100;
  return rest == 0
      ? '$symbol$whole'
      : '$symbol$whole.${rest.toString().padLeft(2, '0')}';
}

class PlanSubscription {
  final String plan;
  final String status;
  final bool active;
  final DateTime? currentPeriodEnd;
  final bool cancelAtPeriodEnd;

  const PlanSubscription({
    required this.plan,
    required this.status,
    required this.active,
    this.currentPeriodEnd,
    this.cancelAtPeriodEnd = false,
  });

  factory PlanSubscription.fromJson(Map<String, dynamic> json) =>
      PlanSubscription(
        plan: json['plan'] as String? ?? '',
        status: json['status'] as String? ?? '',
        active: json['active'] as bool? ?? false,
        currentPeriodEnd:
            DateTime.tryParse(json['currentPeriodEnd'] as String? ?? '')
                ?.toLocal(),
        cancelAtPeriodEnd: json['cancelAtPeriodEnd'] as bool? ?? false,
      );

  /// Stripe's `past_due` still grants access but the card needs fixing.
  bool get pastDue => status == 'past_due';
}

class ClubMembership {
  final String clubId;
  final String name;
  final String role;
  final PlanSubscription? subscription;

  const ClubMembership({
    required this.clubId,
    required this.name,
    required this.role,
    this.subscription,
  });

  bool get isOwner => role == 'OWNER';

  factory ClubMembership.fromJson(Map<String, dynamic> json) => ClubMembership(
        clubId: json['clubId'] as String? ?? '',
        name: json['name'] as String? ?? '',
        role: json['role'] as String? ?? 'MEMBER',
        subscription: _map(json['subscription']) == null
            ? null
            : PlanSubscription.fromJson(_map(json['subscription'])!),
      );
}

/// `GET /billing/subscription`.
class SubscriptionState {
  final bool premium;

  /// `INDIVIDUAL`, `CLUB`, `TRIAL`, `ADMIN`, or null when not premium.
  final String? premiumSource;
  final PlanSubscription? individual;
  final List<ClubMembership> clubs;

  const SubscriptionState({
    required this.premium,
    this.premiumSource,
    this.individual,
    this.clubs = const [],
  });

  static const free = SubscriptionState(premium: false);

  factory SubscriptionState.fromJson(Map<String, dynamic> json) =>
      SubscriptionState(
        premium: json['premium'] as bool? ?? false,
        premiumSource: json['premiumSource'] as String?,
        individual: _map(json['individual']) == null
            ? null
            : PlanSubscription.fromJson(_map(json['individual'])!),
        clubs: (json['clubs'] as List<dynamic>? ?? const [])
            .map(_map)
            .whereType<Map<String, dynamic>>()
            .map(ClubMembership.fromJson)
            .toList(),
      );

  /// True when the user pays for Individual Premium themself.
  bool get hasActiveIndividual => individual?.active ?? false;
}

/// A club as returned by `/clubs` endpoints. `joinCode` and `memberIds`
/// are only sent to the owner.
class Club {
  final String id;
  final String name;
  final String ownerId;
  final String role;
  final int memberCount;
  final String? joinCode;
  final bool subscriptionActive;

  const Club({
    required this.id,
    required this.name,
    required this.ownerId,
    required this.role,
    required this.memberCount,
    this.joinCode,
    this.subscriptionActive = false,
  });

  bool get isOwner => role == 'OWNER';

  factory Club.fromJson(Map<String, dynamic> json) => Club(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        ownerId: json['ownerId'] as String? ?? '',
        role: json['role'] as String? ?? 'MEMBER',
        memberCount: (json['memberCount'] as num?)?.toInt() ?? 0,
        joinCode: json['joinCode'] as String?,
        subscriptionActive: json['subscriptionActive'] as bool? ?? false,
      );
}

/// A failed billing or club request, with the backend's error code
/// (`ALREADY_SUBSCRIBED`, `PREMIUM_REQUIRED`, ...) when it sent one.
class BillingException implements Exception {
  final int statusCode;
  final String? code;
  final String message;

  const BillingException(this.statusCode, this.code, this.message);

  /// No response reached the app (offline, DNS, CORS, timeout).
  bool get isNetwork => statusCode == 0;

  @override
  String toString() => 'BillingException($statusCode, $code, $message)';
}
