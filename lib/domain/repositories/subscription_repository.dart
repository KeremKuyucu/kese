import '../models/subscription.dart';

/// Abstract repository contract for recurring subscriptions.
abstract class SubscriptionRepository {
  /// Emits all non-deleted subscriptions reactively whenever records change.
  Stream<List<Subscription>> watchSubscriptions();

  Future<List<Subscription>> getSubscriptions();

  Future<Subscription?> getSubscriptionById(String id);

  Future<void> addSubscription(Subscription subscription);

  Future<void> updateSubscription(Subscription subscription);

  /// Marks the subscription as paid, advancing `renewalDate` by one
  /// `billingCycle`.
  Future<void> markAsPaid(String id);

  /// Reactivates a cancelled or paused subscription, advancing `renewalDate`
  /// into the future if it has already passed.
  Future<void> reactivateSubscription(String id);

  Future<void> softDeleteSubscription(String id);

  void dispose();
}
