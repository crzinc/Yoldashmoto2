import 'dart:async';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:latlong2/latlong.dart';
import 'backend.dart';
import 'config.dart';
import 'geo.dart';
import 'prefs.dart';
import 'services.dart';
import 'store.dart';
import 'telemetry.dart';

// Courier agency fleets (Readme §15, B2B): the owner sees only the couriers
// who joined with the fleet's code, on the map while their shift is on,
// with their SOS / crash; everyone in the fleet sees the km leaderboard.
// Server side: supabase/schema.sql "v9 · Fleets".

enum FleetRole { none, owner, courier }

class FleetInfo {
  final FleetRole role;
  final String? id, name, code, ownerName;
  final int members;
  final bool onShift;
  const FleetInfo({
    this.role = FleetRole.none,
    this.id,
    this.name,
    this.code,
    this.ownerName,
    this.members = 0,
    this.onShift = false,
  });
}

/// Open SOS or crash of a courier.
class FleetAlert {
  final String id;
  final LatLng point;
  final DateTime at;
  final bool crash;
  const FleetAlert({required this.id, required this.point, required this.at, required this.crash});
}

class FleetCourier {
  final String id, name;
  final String? phone;
  final LatLng? point;
  final double speedKmh, kmToday;
  final bool onShift;
  final DateTime? seenAt;
  final FleetAlert? alert;
  const FleetCourier({
    required this.id,
    required this.name,
    this.phone,
    this.point,
    this.speedKmh = 0,
    this.kmToday = 0,
    this.onShift = false,
    this.seenAt,
    this.alert,
  });

  /// Where to drive to help: the SOS point, else the last position.
  LatLng? get helpPoint => alert?.point ?? point;
}

class FleetBoardRow {
  final String id, name;
  final double km;
  final int rank;
  const FleetBoardRow({required this.id, required this.name, required this.km, required this.rank});
}

class FleetDay {
  final String courierId, name;
  final DateTime day;
  final double km, maxKmh;
  final int rideSec;
  const FleetDay({
    required this.courierId,
    required this.name,
    required this.day,
    required this.km,
    required this.rideSec,
    required this.maxKmh,
  });
}

/// One courier's totals over a report period.
class FleetTotals {
  final String courierId, name;
  final double km, maxKmh;
  final int rideSec, activeDays;
  const FleetTotals(this.courierId, this.name, this.km, this.rideSec, this.maxKmh, this.activeDays);
  double get avgKmh => rideSec < 60 ? 0 : km / (rideSec / 3600);
}

List<FleetTotals> fleetTotals(List<FleetDay> days) {
  final by = <String, List<FleetDay>>{};
  for (final d in days) {
    (by[d.courierId] ??= []).add(d);
  }
  final out = [
    for (final e in by.entries)
      FleetTotals(
        e.key,
        e.value.first.name,
        e.value.fold(0.0, (s, d) => s + d.km),
        e.value.fold(0, (s, d) => s + d.rideSec),
        e.value.fold(0.0, (s, d) => max(s, d.maxKmh)),
        e.value.where((d) => d.km >= .5).length,
      )
  ]..sort((a, b) => b.km.compareTo(a.km));
  return out;
}

/// Fleet km per calendar day over [from]..[to] (zero-filled).
List<(DateTime, double)> fleetPerDay(List<FleetDay> days, DateTime from, DateTime to) {
  final sum = <DateTime, double>{};
  for (final d in days) {
    final k = DateTime(d.day.year, d.day.month, d.day.day);
    sum[k] = (sum[k] ?? 0) + d.km;
  }
  final out = <(DateTime, double)>[];
  for (var d = DateTime(from.year, from.month, from.day); !d.isAfter(to); d = DateTime(d.year, d.month, d.day + 1)) {
    out.add((d, sum[d] ?? 0));
  }
  return out;
}

/// Consecutive days up to today (or yesterday) with at least 1 km.
int fleetStreak(List<FleetDay> mine, DateTime today) {
  final rode = {for (final d in mine) if (d.km >= 1) DateTime(d.day.year, d.day.month, d.day.day)};
  var d = DateTime(today.year, today.month, today.day);
  if (!rode.contains(d)) d = DateTime(d.year, d.month, d.day - 1);
  var n = 0;
  while (rode.contains(d)) {
    n++;
    d = DateTime(d.year, d.month, d.day - 1);
  }
  return n;
}

enum FleetJoin { ok, notFound, already, limited, failed }

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

String _date(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class FleetRepo {
  static double _d(dynamic v) => v is num ? v.toDouble() : (double.tryParse('$v') ?? 0);

  static Future<FleetInfo> mine() async {
    if (!hasSupabase) return _Demo.info();
    if (myUid == null) return const FleetInfo();
    final r = Map<String, dynamic>.from(await sb.rpc('fleet_mine') as Map);
    final role = switch (r['role']) { 'owner' => FleetRole.owner, 'courier' => FleetRole.courier, _ => FleetRole.none };
    return FleetInfo(
      role: role,
      id: r['id'] as String?,
      name: r['name'] as String?,
      code: r['code'] as String?,
      ownerName: r['owner_name'] as String?,
      members: (r['members'] as num?)?.toInt() ?? 0,
      onShift: r['on_shift'] == true,
    );
  }

  static Future<String?> create(String name) async {
    if (!hasSupabase) return _Demo.create(name);
    try {
      final r = Map<String, dynamic>.from(await sb.rpc('fleet_create', params: {'p_name': name}) as Map);
      return r['code'] as String?;
    } catch (e, st) {
      reportError(e, st, 'fleet.create');
      return null;
    }
  }

  static Future<FleetJoin> join(String code) async {
    if (!hasSupabase) return _Demo.join(code);
    try {
      final id = await sb.rpc('fleet_join', params: {'p_code': code});
      return id == null ? FleetJoin.notFound : FleetJoin.ok;
    } catch (e) {
      final s = '$e';
      if (s.contains('fleet_exists')) return FleetJoin.already;
      if (s.contains('rate_limit')) return FleetJoin.limited;
      return FleetJoin.failed;
    }
  }

  static Future<bool> _call(String fn, [Map<String, dynamic>? params]) async {
    try {
      await sb.rpc(fn, params: params);
      return true;
    } catch (e, st) {
      reportError(e, st, fn);
      return false;
    }
  }

  static Future<bool> leave() async => hasSupabase ? _call('fleet_leave') : _Demo.leave();
  static Future<bool> kick(String courier) async =>
      hasSupabase ? _call('fleet_kick', {'c': courier}) : _Demo.kick(courier);
  static Future<bool> rename(String name) async =>
      hasSupabase ? _call('fleet_rename', {'p_name': name}) : _Demo.rename(name);
  static Future<bool> deleteFleet() async => hasSupabase ? _call('fleet_delete') : _Demo.leave();

  static Future<String?> regenCode() async {
    if (!hasSupabase) return _Demo.regen();
    try {
      return await sb.rpc('fleet_regen_code') as String?;
    } catch (e, st) {
      reportError(e, st, 'fleet.regen');
      return null;
    }
  }

  static Future<List<FleetCourier>> live() async {
    if (!hasSupabase) return _Demo.live();
    final rows = await sb.rpc('fleet_live_list') as List;
    return [
      for (final r in rows.cast<Map>())
        FleetCourier(
          id: r['courier'] as String,
          name: (r['name'] as String?) ?? '—',
          phone: r['phone'] as String?,
          point: r['lat'] == null ? null : LatLng(_d(r['lat']), _d(r['lng'])),
          speedKmh: _d(r['speed_kmh']),
          kmToday: _d(r['km_today']),
          onShift: r['on_shift'] == true,
          seenAt: DateTime.tryParse('${r['seen_at']}')?.toLocal(),
          alert: r['sos_id'] == null
              ? null
              : FleetAlert(
                  id: r['sos_id'] as String,
                  point: LatLng(_d(r['sos_lat']), _d(r['sos_lng'])),
                  at: DateTime.tryParse('${r['sos_at']}')?.toLocal() ?? DateTime.now(),
                  crash: r['sos_auto'] == true,
                ),
        )
    ];
  }

  /// Leaderboard over the last [days] days (1 = today).
  static Future<List<FleetBoardRow>> board(int days) async {
    if (!hasSupabase) return _Demo.board(days);
    final rows = await sb.rpc('fleet_board', params: {'days': days}) as List;
    return [
      for (final r in rows.cast<Map>())
        FleetBoardRow(
            id: r['courier'] as String,
            name: (r['name'] as String?) ?? '—',
            km: _d(r['km']),
            rank: (r['rank'] as num?)?.toInt() ?? 0)
    ];
  }

  /// Owner's report: every courier's days over the last [days] days.
  static Future<List<FleetDay>> report(int days) async {
    final to = _today();
    final from = to.subtract(Duration(days: days - 1));
    if (!hasSupabase) return _Demo.report(from, to);
    final rows = await sb.rpc('fleet_report', params: {'p_from': _date(from), 'p_to': _date(to)}) as List;
    return [for (final r in rows.cast<Map>()) _day(r, r['courier'] as String, (r['name'] as String?) ?? '—')];
  }

  /// The caller's own days (courier screen).
  static Future<List<FleetDay>> myDays(int days) async {
    if (!hasSupabase) return _Demo.myDays(days);
    final rows = await sb.rpc('fleet_my_days', params: {'days': days}) as List;
    return [for (final r in rows.cast<Map>()) _day(r, myUid ?? '', '')];
  }

  static FleetDay _day(Map r, String id, String name) => FleetDay(
        courierId: id,
        name: name,
        day: DateTime.tryParse('${r['day']}') ?? _today(),
        km: _d(r['km']),
        rideSec: (r['ride_sec'] as num?)?.toInt() ?? 0,
        maxKmh: _d(r['max_kmh']),
      );

  static Future<void> ping(LatLng p, double kmh, double km) async {
    if (!hasSupabase) return _Demo.ping(km);
    try {
      await sb.rpc('fleet_ping', params: {'p_lat': p.latitude, 'p_lng': p.longitude, 'p_kmh': kmh, 'p_km': km});
    } catch (e, st) {
      reportError(e, st, 'fleet.ping');
    }
  }

  static Future<void> shiftOff() async {
    if (!hasSupabase) return _Demo.shift(false);
    await _call('fleet_shift', {'p_on': false});
  }

  /// Demo only: the screens show either side of a fleet.
  static bool get demo => !hasSupabase;
  static void demoSwitch(FleetRole r) => _Demo.role = r;
}

// ───────────────────────────── Providers ─────────────────────────────

final fleetProvider = FutureProvider<FleetInfo>((_) => FleetRepo.mine());
final fleetLiveProvider = FutureProvider.autoDispose<List<FleetCourier>>((_) => FleetRepo.live());
final fleetBoardProvider = FutureProvider.autoDispose.family<List<FleetBoardRow>, int>((_, d) => FleetRepo.board(d));
final fleetReportProvider = FutureProvider.autoDispose.family<List<FleetDay>, int>((_, d) => FleetRepo.report(d));
final fleetMyDaysProvider = FutureProvider.autoDispose<List<FleetDay>>((_) => FleetRepo.myDays(30));

/// Courier's shift: while on, GPS fixes add up to km and the position is
/// sent to the fleet owner every [_every].
class FleetShift extends StateNotifier<bool> {
  final Ref ref;
  FleetShift(this.ref) : super(false) {
    SharedPreferences.getInstance().then((p) {
      if (p.getBool(_key) == true && mounted) start();
    });
  }

  static const _key = 'ym.fleetShift';
  static const _every = Duration(seconds: 30);
  StreamSubscription<Position>? _sub;
  Timer? _timer;
  Position? _last;
  double _pending = 0, _speed = 0;
  LatLng? _at;

  Future<void> start() async {
    if (state) return;
    state = true;
    unawaited(Prefs.setBool(_key, true));
    final loc = ref.read(locationServiceProvider);
    unawaited(loc.start());
    _sub = loc.positions.listen(_onFix, onError: (_) {});
    _timer = Timer.periodic(_every, (_) => _flush());
    final here = ref.read(locationProvider);
    if (here != null) {
      _at = here;
      unawaited(FleetRepo.ping(here, 0, 0));
    }
  }

  Future<void> stop() async {
    if (!state) return;
    await _flush();
    state = false;
    unawaited(Prefs.setBool(_key, false));
    await _sub?.cancel();
    _sub = null;
    _timer?.cancel();
    _last = null;
    await FleetRepo.shiftOff();
  }

  void _onFix(Position p) {
    _at = LatLng(p.latitude, p.longitude);
    _speed = max(0, p.speed) * 3.6;
    final prev = _last;
    if (p.accuracy > 40) return; // indoor / bad fix: skip it entirely
    _last = p;
    if (prev == null) return;
    final km = fleetStep(LatLng(prev.latitude, prev.longitude), _at!,
        p.timestamp.difference(prev.timestamp));
    _pending += km;
    ref.read(fleetShiftKmProvider.notifier).state += km;
  }

  Future<void> _flush() async {
    final at = _at;
    if (at == null) return;
    final km = _pending;
    _pending = 0;
    await FleetRepo.ping(at, _speed, km);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    super.dispose();
  }
}

/// Km between two fixes, or 0 for GPS jitter (< 10 m) and jumps faster
/// than 150 km/h.
double fleetStep(LatLng a, LatLng b, Duration dt) {
  final km = kmBetween(a, b);
  if (km < .01) return 0;
  final h = dt.inMilliseconds / 3.6e6;
  if (h <= 0 || km / h > 150) return 0;
  return km;
}

final fleetShiftProvider = StateNotifierProvider<FleetShift, bool>((ref) => FleetShift(ref));

/// Km counted this shift on this phone (shown live on the courier screen).
final fleetShiftKmProvider = StateProvider<double>((_) => 0);

// ───────────────────────────── Demo ─────────────────────────────

/// In-memory fleet for the keyless preview: couriers drive loops around
/// Baku and one of them has just crashed.
class _Demo {
  static FleetRole role = AppConfig.showcase ? FleetRole.owner : FleetRole.none;
  static String name = 'Sürət Kuryer';
  static String code = 'YM7K2Q9D';
  static bool onShift = false;
  static double myKmToday = 0;
  static final kicked = <String>{};

  static const me = 'me';
  static const couriers = [
    ('c1', 'Nigar Əliyeva', 40.3953, 49.8822, 1.4),
    ('c2', 'Elvin Məmmədov', 40.4093, 49.8671, 1.1),
    ('c3', 'Rauf Həsənov', 40.3777, 49.8920, 1.3),
    ('c4', 'Aysel Quliyeva', 40.4210, 49.8450, 0.9),
    ('c5', 'Tural İsmayılov', 40.4020, 49.8350, 1.2),
    ('c6', 'Kənan Rzayev', 40.3870, 49.8560, 1.0),
    ('c7', 'Leyla Babayeva', 40.4300, 49.8700, 0.8),
    ('c8', 'Orxan Nəbiyev', 40.4150, 49.9000, 1.15),
  ];

  static List<(String, String, double, double, double)> get _crew =>
      [for (final c in couriers) if (!kicked.contains(c.$1)) c];

  static FleetInfo info() => switch (role) {
        FleetRole.owner => FleetInfo(role: role, id: 'f1', name: name, code: code, members: _crew.length),
        FleetRole.courier => FleetInfo(
            role: role, id: 'f1', name: name, ownerName: 'Fərid Kərimov', members: _crew.length + 1, onShift: onShift),
        FleetRole.none => const FleetInfo(),
      };

  static String create(String n) {
    role = FleetRole.owner;
    name = n;
    return code;
  }

  static FleetJoin join(String c) {
    if (c.trim().length < 4) return FleetJoin.notFound;
    role = FleetRole.courier;
    return FleetJoin.ok;
  }

  static bool leave() {
    role = FleetRole.none;
    onShift = false;
    return true;
  }

  static bool kick(String id) => kicked.add(id);
  static bool rename(String n) {
    name = n;
    return true;
  }

  static String regen() {
    final r = Random();
    const a = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    return code = [for (var i = 0; i < 8; i++) a[r.nextInt(a.length)]].join();
  }

  static void ping(double km) {
    onShift = true;
    myKmToday += km;
  }

  static void shift(bool on) => onShift = on;

  /// Stable pseudo-random km for a courier on a day.
  static double _km(String id, DateTime day, double pace) {
    final seed = id.codeUnits.fold(0, (s, c) => s * 31 + c) ^ (day.difference(DateTime(2026)).inDays * 7919);
    final r = Random(seed);
    if (day.weekday == DateTime.sunday && r.nextDouble() < .6) return 0; // day off
    if (r.nextDouble() < .08) return 0;
    return ((45 + r.nextDouble() * 95) * pace * 10).roundToDouble() / 10;
  }

  /// Share of today's ride done by now (working day 09:00–23:00).
  static double get _dayPart {
    final n = DateTime.now();
    return ((n.hour + n.minute / 60 - 9) / 14).clamp(.15, 1.0);
  }

  static double _kmOn(String id, DateTime day, double pace) {
    final k = _km(id, day, pace);
    return day == _today() ? (k * _dayPart * 10).roundToDouble() / 10 : k;
  }

  static List<FleetCourier> live() {
    final t = DateTime.now().millisecondsSinceEpoch / 1000;
    final out = <FleetCourier>[];
    for (final (i, c) in _crew.indexed) {
      final (id, n, lat, lng, pace) = c;
      final off = i == 6; // one courier off shift
      final crashed = id == 'c1';
      final a = t / (240 + i * 37) + i;
      final p = crashed ? LatLng(lat, lng) : LatLng(lat + .006 * sin(a), lng + .008 * cos(a * 1.3));
      out.add(FleetCourier(
        id: id,
        name: n,
        phone: '+99400000001$i',
        point: off ? null : p,
        speedKmh: crashed || off ? 0 : (18 + 22 * (sin(a * 3).abs())).roundToDouble(),
        kmToday: _kmOn(id, _today(), pace),
        onShift: !off,
        seenAt: DateTime.now().subtract(Duration(minutes: off ? 95 : (i % 3))),
        alert: crashed
            ? FleetAlert(id: 'sos-c1', point: p, at: DateTime.now().subtract(const Duration(minutes: 4)), crash: true)
            : null,
      ));
    }
    out.sort((a, b) => (b.alert != null ? 1 : 0) - (a.alert != null ? 1 : 0));
    return out;
  }

  static List<FleetDay> report(DateTime from, DateTime to) => [
        for (var d = from; !d.isAfter(to); d = DateTime(d.year, d.month, d.day + 1))
          for (final (id, n, _, _, pace) in _crew)
            if (_kmOn(id, d, pace) > 0)
              FleetDay(
                courierId: id,
                name: n,
                day: d,
                km: _kmOn(id, d, pace),
                rideSec: (_kmOn(id, d, pace) / (24 + pace * 4) * 3600).round(),
                maxKmh: 48 + (_kmOn(id, d, pace) % 17),
              ),
      ];

  static List<FleetDay> myDays(int days) {
    final to = _today();
    return [
      for (var i = days - 1; i >= 0; i--)
        if (_mine(to.subtract(Duration(days: i))) case final k when k > 0)
          FleetDay(
            courierId: me,
            name: '',
            day: to.subtract(Duration(days: i)),
            km: k,
            rideSec: (k / 27 * 3600).round(),
            maxKmh: 52,
          )
    ];
  }

  static double _mine(DateTime d) =>
      d == _today() ? (max(_kmOn(me, d, 1.05), 18.6) + myKmToday) : _kmOn(me, d, 1.05);

  static List<FleetBoardRow> board(int days) {
    final to = _today();
    double sum(String id, double pace) {
      var s = 0.0;
      for (var i = 0; i < days; i++) {
        final d = to.subtract(Duration(days: i));
        s += id == me ? _mine(d) : _kmOn(id, d, pace);
      }
      return (s * 10).roundToDouble() / 10;
    }

    final rows = [
      for (final (id, n, _, _, pace) in _crew) (id, n, sum(id, pace)),
      if (role == FleetRole.courier) (me, 'Siz', sum(me, 1.05)),
    ]..sort((a, b) => b.$3.compareTo(a.$3));
    return [for (final (i, r) in rows.indexed) FleetBoardRow(id: r.$1, name: r.$2, km: r.$3, rank: i + 1)];
  }

  /// The demo courier's id on the board.
  static String get meId => me;
}

/// Courier id of the signed-in user (for highlighting on the board).
String? get fleetMeId => hasSupabase ? myUid : _Demo.meId;
