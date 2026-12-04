import '../entities/track_entity.dart';
import '../entities/subscription_entity.dart';

abstract class IMusicRepository {
  Future<List<TrackEntity>> getTracks();
  Future<void> addLocalTracks(List<TrackEntity> localTracks);
}

abstract class ISubscriptionRepository {
  Future<SubscriptionEntity> getSubscription();
  Future<SubscriptionEntity> subscribeVip();
  Future<SubscriptionEntity> cancelVip();
}
