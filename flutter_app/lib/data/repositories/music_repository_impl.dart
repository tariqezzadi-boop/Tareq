import '../../domain/entities/track_entity.dart';
import '../../domain/entities/subscription_entity.dart';
import '../../domain/repositories/music_repository.dart';
import '../datasources/local_music_datasource.dart';

class MusicRepositoryImpl implements IMusicRepository {
  final LocalMusicDataSource _dataSource;

  MusicRepositoryImpl(this._dataSource);

  @override
  Future<List<TrackEntity>> getTracks() async {
    return _dataSource.getTracks();
  }

  @override
  Future<void> addLocalTracks(List<TrackEntity> localTracks) async {
    _dataSource.addLocalTracks(localTracks);
  }
}

class SubscriptionRepositoryImpl implements ISubscriptionRepository {
  final LocalMusicDataSource _dataSource;

  SubscriptionRepositoryImpl(this._dataSource);

  @override
  Future<SubscriptionEntity> getSubscription() async {
    return _dataSource.getSubscription();
  }

  @override
  Future<SubscriptionEntity> subscribeVip() async {
    return _dataSource.setVip(true);
  }

  @override
  Future<SubscriptionEntity> cancelVip() async {
    return _dataSource.setVip(false);
  }
}
