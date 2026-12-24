import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'backend.dart';
import 'config.dart';
import 'prefs.dart';
import 'services.dart';
import 'store.dart';
import 'telemetry.dart';

// ───────────────────────── Friends, live location, group rides ─────────────────────────

enum FriendState { friend, incoming, outgoing }

class Friend {
  final String id, name;
  final String? username, photoUrl;
  final FriendState state;
  const Friend({required this.id, required this.name, this.username, this.photoUrl, required this.state});
}

/// A friend or ride member with their last known position.
class LiveRider {
  final String id, name;
  final String? username, photoUrl;
  final LatLng? point;
  final double speedKmh;
  final DateTime? updatedAt;
  const LiveRider({required this.id, required this.name, this.username, this.photoUrl, this.point, this.speedKmh = 0, this.updatedAt});

  /// No fresh position for 3 minutes: phone off, no signal or app closed.
  bool get stale => updatedAt == null || DateTime.now().difference(updatedAt!).inMinutes >= 3;
}

class Ride {
  final String id, name, code, owner;
  const Ride({required this.id, required this.name, required this.code, required this.owner});
}

class ShareLink {
  final String token;
  final DateTime expiresAt;
  const ShareLink(this.token, this.expiresAt);
  bool get active => expiresAt.isAfter(DateTime.now());
  String get url => 'https://yoldashmoto-teal.vercel.app/canli/$token';
}

LiveRider _live(Map r) => LiveRider(
      id: r['id'] as String,
      name: (r['name'] as String?)?.trim().isNotEmpty == true ? r['name'] as String : (r['username'] as String? ?? ''),
      username: r['username'] as String?,
      photoUrl: r['photo_url'] as String?,
      point: r['lat'] == null ? null : LatLng((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble()),
      speedKmh: (r['speed_kmh'] as num?)?.toDouble() ?? 0,
      updatedAt: DateTime.tryParse('${r['updated_at']}')?.toLocal(),
    );

/// Keyless demo (store screenshots, previews): a few friends and a ride.
class _Demo {
  static Ride? ride = AppConfig.showcase ? const Ride(id: 'demo', name: 'Qəbələ turu', code: 'K7M2QX', owner: '') : null;
  static DateTime ago(int s) => DateTime.now().subtract(Duration(seconds: s));
  static const friends = [
    Friend(id: 'd1', name: 'Elvin Məmmədov', username: 'elvin', state: FriendState.friend),
    Friend(id: 'd2', name: 'Nigar Əliyeva', username: 'nigar', state: FriendState.friend),
    Friend(id: 'd3', name: 'Rauf Həsənov', username: 'rauf', state: FriendState.friend),
    Friend(id: 'd4', name: 'Tural İsmayılov', username: 'tural', state: FriendState.incoming),
  ];
  static List<LiveRider> live() => [
        LiveRider(id: 'd1', name: 'Elvin Məmmədov', username: 'elvin', point: const LatLng(40.4128, 49.8612), speedKmh: 42, updatedAt: ago(15)),
        LiveRider(id: 'd2', name: 'Nigar Əliyeva', username: 'nigar', point: const LatLng(40.3978, 49.8835), speedKmh: 0, updatedAt: ago(60)),
        LiveRider(id: 'd3', name: 'Rauf Həsənov', username: 'rauf', point: const LatLng(40.4205, 49.8890), speedKmh: 0, updatedAt: ago(900)),
      ];
  static List<LiveRider> rideLive() => [
        LiveRider(id: 'd1', name: 'Elvin Məmmədov', username: 'elvin', point: const LatLng(40.4071, 49.8668), speedKmh: 54, updatedAt: ago(8)),
        LiveRider(id: 'd2', name: 'Nigar Əliyeva', username: 'nigar', point: const LatLng(40.4018, 49.8641), speedKmh: 51, updatedAt: ago(12)),
        LiveRider(id: 'd3', name: 'Rauf Həsənov', username: 'rauf', point: const LatLng(40.4095, 49.8742), speedKmh: 49, updatedAt: ago(6)),
        LiveRider(id: 'd5', name: 'Kamal Quliyev', username: 'kamal', point: const LatLng(40.3860, 49.8420), speedKmh: 12, updatedAt: ago(20)),
      ];
}

class SocialRepo {
  static Future<List<Friend>> friends() async {
    if (!hasSupabase) return _Demo.friends;
    final rows = await sb.rpc('friends_list') as List;
    return [
      for (final r in rows.cast<Map>())
        Friend(
          id: r['id'] as String,
          name: (r['name'] as String?)?.trim().isNotEmpty == true ? r['name'] as String : (r['username'] as String? ?? ''),
          username: r['username'] as String?,
          photoUrl: r['photo_url'] as String?,
          state: FriendState.values.byName(r['state'] as String),
        ),
    ];
  }

  /// 'sent' | 'accepted' | 'already' | 'not_found' | 'self' | 'blocked'
  static Future<String> request(String username) async => await sb.rpc('friend_request', params: {'p_username': username}) as String;
  static Future<void> respond(String id, bool accept) => sb.rpc('friend_respond', params: {'p_other': id, 'p_accept': accept});
  static Future<void> remove(String id) => sb.rpc('friend_remove', params: {'p_other': id});
  static Future<void> setSharing(bool on) async => !hasSupabase ? null : sb.rpc('set_friend_sharing', params: {'p_on': on});

  static Future<List<LiveRider>> friendsLive() async {
    if (!hasSupabase) return _Demo.live();
    final rows = await sb.rpc('friends_live') as List;
    return [for (final r in rows.cast<Map>()) _live(r)];
  }

  static Future<Ride?> myRide() async {
    if (!hasSupabase) return _Demo.ride;
    final rows = await sb.rpc('ride_mine') as List;
    if (rows.isEmpty) return null;
    final r = rows.first as Map;
    return Ride(id: r['id'] as String, name: r['name'] as String, code: r['code'] as String, owner: r['owner'] as String);
  }

  static Future<void> createRide(String name) async {
    if (!hasSupabase) {
      _Demo.ride = Ride(id: 'demo', name: name, code: 'K7M2QX', owner: '');
      return;
    }
    await sb.rpc('ride_create', params: {'p_name': name});
  }

  /// false = no such ride (wrong code, ended or older than a day).
  static Future<bool> joinRide(String code) async {
    if (!hasSupabase) {
      _Demo.ride = Ride(id: 'demo', name: 'Qəbələ turu', code: code.toUpperCase(), owner: 'd1');
      return true;
    }
    return await sb.rpc('ride_join', params: {'p_code': code}) != null;
  }

  static Future<void> leaveRide() async {
    if (!hasSupabase) {
      _Demo.ride = null;
      return;
    }
    await sb.rpc('ride_leave');
  }

  static Future<List<LiveRider>> rideLive() async {
    if (!hasSupabase) return _Demo.ride == null ? const [] : _Demo.rideLive();
    final rows = await sb.rpc('ride_live') as List;
    return [for (final r in rows.cast<Map>()) _live(r)];
  }

  static Future<ShareLink?> myLink() async {
    if (!hasSupabase) return null;
    final r = await sb.rpc('share_link_mine');
    return r == null ? null : ShareLink(r['token'] as String, DateTime.parse(r['expires_at'] as String).toLocal());
  }

  static Future<ShareLink> createLink(int hours) async {
    final r = await sb.rpc('share_link_create', params: {'p_hours': hours}) as Map;
    return ShareLink(r['token'] as String, DateTime.parse(r['expires_at'] as String).toLocal());
  }

  static Future<void> stopLink() => sb.rpc('share_link_stop');

  static Future<void> ping(LatLng p, double kmh, double heading) async {
    try {
      await sb.rpc('live_ping', params: {'p_lat': p.latitude, 'p_lng': p.longitude, 'p_kmh': kmh, 'p_heading': heading});
    } catch (e, st) {
      reportError(e, st, 'social.ping');
    }
  }
}

/// What the rider shares right now, and with whom.
class SocialState {
  /// Friends see me (ghost mode off).
  final bool sharing;
  final bool hasFriends;
  final Ride? ride;
  final ShareLink? link;
  const SocialState({this.sharing = true, this.hasFriends = false, this.ride, this.link});

  /// Anyone to send my position to.
  bool get broadcasting => (sharing && hasFriends) || ride != null || (link?.active ?? false);

  SocialState copyWith({bool? sharing, bool? hasFriends, Ride? ride, bool clearRide = false, ShareLink? link, bool clearLink = false}) =>
      SocialState(
        sharing: sharing ?? this.sharing,
        hasFriends: hasFriends ?? this.hasFriends,
        ride: clearRide ? null : (ride ?? this.ride),
        link: clearLink ? null : (link ?? this.link),
      );
}

/// Keeps [SocialState] and sends my position (≤ 1 / 20 s, ≤ 1 / 60 s standing
/// still) while friends, a group ride or a live link may be watching.
class SocialNotifier extends StateNotifier<SocialState> {
  SocialNotifier(this.ref) : super(const SocialState());
  final Ref ref;
  static const _key = 'ym.shareFriends';
  StreamSubscription<Position>? _sub;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);
  LatLng? _lastAt;

  Future<void> start() async {
    _sub ??= ref.read(locationServiceProvider).positions.listen(_onFix, onError: (_) {});
    final saved = (await SharedPreferences.getInstance()).getBool(_key);
    if (saved != null && mounted) state = state.copyWith(sharing: saved);
    await refresh();
  }

  Future<void> refresh() async {
    if (!hasSupabase) {
      state = state.copyWith(hasFriends: true, ride: _Demo.ride, clearRide: _Demo.ride == null);
      return;
    }
    if (myUid == null) return;
    try {
      final r = await Future.wait([SocialRepo.friends(), SocialRepo.myRide(), SocialRepo.myLink()]);
      if (!mounted) return;
      state = SocialState(
        sharing: state.sharing,
        hasFriends: (r[0] as List<Friend>).any((f) => f.state == FriendState.friend),
        ride: r[1] as Ride?,
        link: r[2] as ShareLink?,
      );
    } catch (e, st) {
      reportError(e, st, 'social.refresh');
    }
  }

  Future<void> setSharing(bool on) async {
    state = state.copyWith(sharing: on);
    await Prefs.setBool(_key, on);
    await SocialRepo.setSharing(on);
  }

  void setRide(Ride? r) => state = r == null ? state.copyWith(clearRide: true) : state.copyWith(ride: r);
  void setLink(ShareLink? l) => state = l == null ? state.copyWith(clearLink: true) : state.copyWith(link: l);
  void setHasFriends(bool v) => state = state.copyWith(hasFriends: v);

  /// Send now (e.g. right after joining a ride), not on the next fix.
  void pingNow() {
    final at = ref.read(locationProvider);
    if (at == null || !state.broadcasting) return;
    _last = DateTime.now();
    _lastAt = at;
    unawaited(SocialRepo.ping(at, 0, 0));
  }

  void _onFix(Position p) {
    if (!state.broadcasting || myUid == null) return;
    final at = LatLng(p.latitude, p.longitude);
    final since = DateTime.now().difference(_last).inSeconds;
    final moved = _lastAt == null || const Distance().as(LengthUnit.Meter, _lastAt!, at) > 25;
    if (since < 20 || (!moved && since < 60)) return;
    _last = DateTime.now();
    _lastAt = at;
    unawaited(SocialRepo.ping(at, p.speed < 0 ? 0 : p.speed * 3.6, p.heading));
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

final socialProvider = StateNotifierProvider<SocialNotifier, SocialState>((ref) => SocialNotifier(ref));

/// Friends' positions for the map, every 20 s while something watches.
final friendsLiveProvider = StreamProvider.autoDispose<List<LiveRider>>((ref) async* {
  while (true) {
    try {
      yield await SocialRepo.friendsLive();
    } catch (e, st) {
      reportError(e, st, 'social.friendsLive');
    }
    await Future<void>.delayed(const Duration(seconds: 20));
  }
});

/// Group ride members, every 10 s while the ride screen is open.
final rideLiveProvider = StreamProvider.autoDispose<List<LiveRider>>((ref) async* {
  while (true) {
    try {
      yield await SocialRepo.rideLive();
    } catch (e, st) {
      reportError(e, st, 'social.rideLive');
    }
    await Future<void>.delayed(const Duration(seconds: 10));
  }
});

// ───────────────────────── Saved listing searches ─────────────────────────

/// A market filter the rider wants to hear about: a push for each new
/// listing that matches (sent by the server).
class SavedSearch {
  final String id, label;
  final String? type, engine, brand, model, city;
  final int? priceMax;
  const SavedSearch({required this.id, required this.label, this.type, this.engine, this.brand, this.model, this.city, this.priceMax});
}

class SavedSearchRepo {
  static Future<List<SavedSearch>> list() async {
    if (!hasSupabase || myUid == null) return const [];
    final rows = await sb.from('saved_searches').select().order('created_at', ascending: false);
    return [
      for (final r in rows)
        SavedSearch(
          id: r['id'] as String,
          label: r['label'] as String,
          type: r['type'] as String?,
          engine: r['engine'] as String?,
          brand: r['brand'] as String?,
          model: r['model'] as String?,
          city: r['city'] as String?,
          priceMax: (r['price_max'] as num?)?.toInt(),
        ),
    ];
  }

  static Future<void> add(SavedSearch s) => sb.from('saved_searches').insert({
        'label': s.label,
        'type': s.type,
        'engine': s.engine,
        'brand': s.brand,
        'model': s.model,
        'city': s.city,
        'price_max': s.priceMax,
      });

  static Future<void> remove(String id) => sb.from('saved_searches').delete().eq('id', id);
}

final savedSearchesProvider = FutureProvider.autoDispose<List<SavedSearch>>((ref) => SavedSearchRepo.list());
