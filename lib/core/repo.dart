import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'backend.dart';
import 'demo.dart';
import 'geo.dart';
import 'models.dart';
import 'play_billing.dart';
import 'telemetry.dart';

/// Read/write repository. Supabase when configured, in-memory [Demo]
/// otherwise. Every method is safe to call offline: reads throw (so the
/// UI can show an error state), writes return false.
class Repo {
  static List<String> _strs(dynamic v) =>
      ((v as List?) ?? const []).map((e) => '$e').toList();
  static double _d(dynamic v, [double def = 0]) =>
      v is num ? v.toDouble() : (double.tryParse('$v') ?? def);
  static DateTime _t(dynamic v) =>
      DateTime.tryParse('$v')?.toLocal() ?? DateTime.now();
  static DateTime? _tn(dynamic v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

  /// Paid TOP first, then nearest.
  static int _byTopThenDist(bool aTop, double aKm, bool bTop, double bKm) =>
      aTop != bTop ? (aTop ? -1 : 1) : aKm.compareTo(bKm);

  // ───────────────────────── Directory ─────────────────────────

  static MechanicInfo _mech(Map<String, dynamic> r, LatLng me) {
    final online = r['online'] == true;
    final cur = rowPoint(r, lat: 'cur_lat', lng: 'cur_lng', geom: '_');
    final addr = rowPoint(r, lat: 'addr_lat', lng: 'addr_lng', geom: '_');
    final p = (online ? cur : null) ?? addr ?? cur;
    return MechanicInfo(
      id: r['id'] as String,
      ownerId: r['owner'] as String?,
      name: (r['display_name'] as String?)?.trim().isNotEmpty == true
          ? r['display_name'] as String
          : '—',
      rating: _d(r['rating'], 5),
      distKm: p == null ? 99 : kmBetween(me, p),
      services: {..._strs(r['services']), ..._strs(r['specs'])}.toList(),
      online: online,
      availableNow: r['available_now'] != false,
      verified: r['status'] == 'approved',
      kind: (r['kind'] as String?) ?? 'garage',
      area: r['area'] as String?,
      phone: r['phone'] as String?,
      hours: r['hours'] as String?,
      photoUrl: r['photo_url'] as String?,
      note: r['note'] as String?,
      point: p,
      ordersDone: (r['orders_done'] as num?)?.toInt() ?? 0,
      topUntil: _tn(r['top_until']),
      skills: _strs(r['skills']),
      brands: _strs(r['brands']),
      priceFrom: (r['price_from'] as num?)?.toInt(),
      yearsExp: (r['years_exp'] as num?)?.toInt(),
    );
  }

  static Future<List<MechanicInfo>> mechanics(LatLng me) async {
    if (!hasSupabase) {
      return [
        for (final m in Demo.mechanics)
          MechanicInfo(
              id: m.id,
              name: m.name,
              rating: m.rating,
              distKm: m.point == null ? 99 : kmBetween(me, m.point!),
              services: m.services,
              online: m.online,
              kind: m.kind,
              area: m.area,
              phone: m.phone,
              hours: m.hours,
              point: m.point,
              ordersDone: m.ordersDone,
              topUntil: m.topUntil,
              skills: m.skills,
              brands: m.brands,
              priceFrom: m.priceFrom,
              yearsExp: m.yearsExp)
      ]..sort((a, b) => _byTopThenDist(a.top, a.distKm, b.top, b.distKm));
    }
    return _mapMechs(await _mechRows(), me);
  }

  static Future<List<Map<String, dynamic>>> _mechRows() =>
      sb.from('mechanic_profiles').select().eq('status', 'approved').limit(300);

  static List<MechanicInfo> _mapMechs(List<Map<String, dynamic>> rows, LatLng me) {
    return rows.map((r) => _mech(r, me)).toList()
      ..sort((a, b) => _byTopThenDist(a.top, a.distKm, b.top, b.distKm));
  }

  static TowInfo _tow(Map<String, dynamic> r, LatLng me) {
    final p = rowPoint(r, lat: 'cur_lat', lng: 'cur_lng', geom: '_');
    return TowInfo(
      id: r['id'] as String,
      ownerId: r['owner'] as String?,
      name: (r['name'] as String?) ?? '—',
      distKm: p == null ? 99 : kmBetween(me, p),
      rating: _d(r['rating'], 5),
      priceLines: _strs(r['price_lines']),
      availableNow: r['available_now'] != false,
      verified: r['verified'] == true,
      suspended: r['suspended'] == true,
      phone: r['phone'] as String?,
      area: r['area'] as String?,
      truckType: r['truck_type'] as String?,
      hours: r['hours'] as String?,
      point: p,
      topUntil: _tn(r['top_until']),
      etaMin: (r['eta_min'] as num?)?.toInt(),
      priceFrom: (r['price_from'] as num?)?.toInt(),
      maxBikes: (r['max_bikes'] as num?)?.toInt(),
      priceKm: (r['price_km'] as num?)?.toDouble(),
    );
  }

  static Future<List<TowInfo>> tows(LatLng me) async {
    if (!hasSupabase) {
      return [
        for (final t in Demo.tows)
          TowInfo(
              id: t.id,
              name: t.name,
              distKm: t.point == null ? 99 : kmBetween(me, t.point!),
              rating: t.rating,
              priceLines: t.priceLines,
              availableNow: t.availableNow,
              phone: t.phone,
              truckType: t.truckType,
              hours: t.hours,
              point: t.point,
              topUntil: t.topUntil,
              etaMin: t.etaMin,
              priceFrom: t.priceFrom,
              priceKm: t.priceKm,
              maxBikes: t.maxBikes)
      ]..sort(_towOrder);
    }
    return _mapTows(await _towRows(), me);
  }

  static Future<List<Map<String, dynamic>>> _towRows() =>
      sb.from('tow_profiles').select().eq('verified', true).limit(300);

  static List<TowInfo> _mapTows(List<Map<String, dynamic>> rows, LatLng me) =>
      rows.map((r) => _tow(r, me)).toList()..sort(_towOrder);


  /// Free now first, paid TOP first among those, then nearest.
  static int _towOrder(TowInfo a, TowInfo b) {
    if (a.availableNow != b.availableNow) return a.availableNow ? -1 : 1;
    return _byTopThenDist(a.top, a.distKm, b.top, b.distKm);
  }

  static Future<List<Map<String, dynamic>>> reviewsFor(
      {String? mechanicId, String? towId}) async {
    if (!hasSupabase) return const [];
    try {
      var q = sb.from('reviews').select('stars,text,tags,created_at');
      if (mechanicId != null) q = q.eq('target_mechanic', mechanicId);
      if (towId != null) q = q.eq('target_tow', towId);
      final rows = await q.order('created_at', ascending: false).limit(20);
      return List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      return const [];
    }
  }

  // ───────────────────────── SOS feed ─────────────────────────

  static SosEvent _sos(Map<String, dynamic> r, LatLng me) {
    final p = rowPoint(r) ?? bakuCenter;
    return SosEvent(
      id: r['id'] as String,
      senderId: r['sender'] as String?,
      problemId: (r['problem_id'] as String?) ?? 'other',
      problemIds: _strs(r['problem_ids']),
      point: p,
      createdAt: _t(r['created_at']),
      comment: r['comment'] as String?,
      landmark: r['landmark'] as String?,
      canMove: r['can_move'] != false,
      status: parseSosStatus(r['status'] as String?),
      responders: (r['responders'] as num?)?.toInt() ?? 0,
      distKm: r['dist_km'] is num
          ? (r['dist_km'] as num).toDouble()
          : kmBetween(me, p),
      photos: _strs(r['photos']),
      mechTaken: r['mech_taken'] as String?,
      towTaken: r['tow_taken'] as String?,
    );
  }

  static SosEvent sosFromRow(Map<String, dynamic> r, LatLng me) => _sos(r, me);

  /// Open SOS within [km] (server-side PostGIS filter).
  static Future<List<SosEvent>> nearbySos(LatLng me, double km) async {
    if (!hasSupabase) {
      return [
        for (final s in Demo.sos)
          if (s.open) s.copyWith(distKm: kmBetween(me, s.point))
      ];
    }
    final rows = await sb.rpc('nearby_sos', params: {
      'lat': me.latitude,
      'lng': me.longitude,
      'km': km,
    }) as List;
    return rows
        .map((r) => _sos(Map<String, dynamic>.from(r as Map), me))
        .toList();
  }

  /// One SOS by id (opened from a push before the nearby feed has it).
  /// Null when it is gone or no longer visible.
  static Future<SosEvent?> sosById(String id, LatLng me) async {
    if (!hasSupabase) return Demo.sos.where((s) => s.id == id).firstOrNull;
    final r = await sb.from('sos_events').select().eq('id', id).maybeSingle();
    return r == null ? null : _sos(r, me);
  }

  /// My own open SOS (restores state after restart).
  static Future<SosEvent?> myOpenSos(LatLng me) async {
    final uid = myUid;
    if (uid == null) return null;
    final r = await sb
        .from('sos_events')
        .select()
        .eq('sender', uid)
        .inFilter('status', ['active', 'responded', 'escalated'])
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (r == null) return null;
    final n = await sb.from('sos_responders').count().eq('sos', r['id']);
    return _sos({...r, 'responders': n}, me);
  }

  static Future<List<Contact>> sosResponders(String sosId) async {
    if (!hasSupabase) return const [Contact('Ramil', '+994000000001')];
    try {
      final rows =
          await sb.rpc('sos_responders_list', params: {'s': sosId}) as List;
      return [
        for (final r in rows)
          Contact('${(r as Map)['name'] ?? '—'}', r['phone'] as String?,
              id: r['id'] as String?, kind: r['kind'] as String?)
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<Contact?> sosSender(String sosId) async {
    if (!hasSupabase) return const Contact('Rider', '+994000000002');
    try {
      final rows = await sb.rpc('sos_contact', params: {'s': sosId}) as List;
      if (rows.isEmpty) return null;
      final r = rows.first as Map;
      return Contact('${r['name'] ?? '—'}', r['phone'] as String?);
    } catch (_) {
      return null;
    }
  }

  // ───────────────────────── Orders ─────────────────────────

  static MechOrder _order(Map<String, dynamic> r, {LatLng? me}) {
    final p = rowPoint(r);
    return MechOrder(
      id: r['id'] as String,
      problemId: (r['problem_id'] as String?) ?? 'other',
      problemIds: _strs(r['problem_ids']),
      status: OrderStatusX.parse(r['status'] as String?),
      createdAt: _t(r['created_at']),
      mechanicId: r['mechanic'] as String?,
      riderId: r['rider'] as String?,
      priceAzn: (r['price_approx'] as num?)?.toInt() ?? 15,
      priceFinal: (r['price_final'] as num?)?.toInt(),
      point: p,
      radiusKm: _d(r['radius_km'], 10),
      comment: r['comment'] as String?,
      landmark: r['landmark'] as String?,
      bikeTitle: r['bike_title'] as String?,
      cancelReason: r['cancel_reason'] as String?,
      distKm: r['dist_km'] is num
          ? (r['dist_km'] as num).toDouble()
          : (me != null && p != null ? kmBetween(me, p) : null),
    );
  }

  static MechOrder orderFromRow(Map<String, dynamic> r) => _order(r);

  static Future<MechanicInfo?> mechanicById(String id, LatLng me) async {
    if (!hasSupabase) {
      return Demo.mechanics.where((m) => m.id == id).firstOrNull;
    }
    final r = await sb
        .from('mechanic_profiles')
        .select()
        .eq('id', id)
        .maybeSingle();
    return r == null ? null : _mech(r, me);
  }

  /// Rider's live order (restores after restart), with mechanic attached.
  static Future<MechOrder?> myLiveOrder(LatLng me) async {
    final uid = myUid;
    if (uid == null) return null;
    final r = await sb
        .from('mechanic_orders')
        .select()
        .eq('rider', uid)
        .inFilter('status', [
          'searching',
          'accepted',
          'onTheWay',
          'arrived',
          'inProgress',
          'completed'
        ])
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    if (r == null) return null;
    var o = _order(r);
    if (o.mechanicId != null) {
      final m = await mechanicById(o.mechanicId!, me);
      if (m != null) o = o.copyWith(mechanic: m);
    }
    return o;
  }

  static Future<MechOrder?> orderById(String id) async {
    if (!hasSupabase) return null;
    final r =
        await sb.from('mechanic_orders').select().eq('id', id).maybeSingle();
    return r == null ? null : _order(r);
  }

  /// Other party's name/phone for an order I'm involved in.
  static Future<Contact?> orderContact(String orderId) async {
    if (!hasSupabase) return const Contact('Rider', '+994000000003');
    try {
      final rows =
          await sb.rpc('order_contact', params: {'o': orderId}) as List;
      if (rows.isEmpty) return null;
      final r = rows.first as Map;
      return Contact('${r['name'] ?? '—'}', r['phone'] as String?);
    } catch (_) {
      return null;
    }
  }

  // ───────────────────────── Mechanic workspace ─────────────────────────

  static MechProfile _mp(Map<String, dynamic> r) => MechProfile(
        id: r['id'] as String,
        status: (r['status'] as String?) ?? 'review',
        statusReason: r['status_reason'] as String?,
        kind: (r['kind'] as String?) ?? 'mobile',
        displayName: (r['display_name'] as String?) ?? '',
        services: {..._strs(r['services']), ..._strs(r['specs'])}.toList(),
        area: r['area'] as String?,
        hours: r['hours'] as String?,
        phone: r['phone'] as String?,
        note: r['note'] as String?,
        photoUrl: r['photo_url'] as String?,
        addr: rowPoint(r, lat: 'addr_lat', lng: 'addr_lng', geom: '_'),
        online: r['online'] == true,
        radiusKm: _d(r['radius_km'], 10),
        topUntil: _tn(r['top_until']),
        skills: _strs(r['skills']),
        brands: _strs(r['brands']),
        priceFrom: (r['price_from'] as num?)?.toInt(),
        yearsExp: (r['years_exp'] as num?)?.toInt(),
      );

  static MechProfile? _demoMech;

  static Future<MechProfile?> myMechanicProfile() async {
    if (!hasSupabase) return _demoMech;
    final uid = myUid;
    if (uid == null) return null;
    final r = await sb
        .from('mechanic_profiles')
        .select()
        .eq('owner', uid)
        .limit(1)
        .maybeSingle();
    return r == null ? null : _mp(r);
  }

  static Future<bool> saveMechanicProfile({
    String? id,
    required String kind,
    required String displayName,
    required List<String> services,
    String? area,
    String? hours,
    String? phone,
    String? note,
    String? photoUrl,
    LatLng? addr,
    List<String> skills = const [],
    List<String> brands = const [],
    int? priceFrom,
    int? yearsExp,
  }) async {
    if (!hasSupabase) {
      _demoMech = MechProfile(
          skills: skills,
          brands: brands,
          priceFrom: priceFrom,
          yearsExp: yearsExp,
          photoUrl: photoUrl,
          addr: addr,
          id: id ?? 'me',
          status: (_demoSubs['mechanic']?.live ?? false) ? 'approved' : 'unpaid',
          topUntil: _demoMech?.topUntil,
          kind: kind,
          displayName: displayName,
          services: services,
          area: area,
          hours: hours,
          phone: phone,
          note: note);
      return true;
    }
    final uid = myUid;
    if (uid == null) return false;
    try {
      final row = {
        'owner': uid,
        'kind': kind,
        'display_name': displayName,
        'services': services,
        'area': area,
        'hours': hours,
        'phone': phone,
        'note': note,
        'photo_url': photoUrl,
        'skills': skills,
        'brands': brands,
        'price_from': priceFrom,
        'years_exp': yearsExp,
        // Mobile-only mechanics have no fixed address.
        if (addr != null || kind == 'mobile') 'addr_lat': addr?.latitude,
        if (addr != null || kind == 'mobile') 'addr_lng': addr?.longitude,
      };
      // One page per account: a form opened without the id (e.g. the load
      // failed) updates the existing page instead of creating a second one.
      final target = id ?? (await sb.from('mechanic_profiles').select('id').eq('owner', uid).limit(1).maybeSingle())?['id'] as String?;
      if (target == null) {
        await sb.from('mechanic_profiles').insert(row);
      } else {
        await sb.from('mechanic_profiles').update(row).eq('id', target);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setMechanicOnline(String id, bool online,
      {LatLng? at, double? radiusKm}) async {
    if (!hasSupabase) {
      final m = _demoMech;
      if (m != null) {
        _demoMech = MechProfile(
            skills: m.skills, brands: m.brands, priceFrom: m.priceFrom, yearsExp: m.yearsExp,
            id: m.id,
            status: m.status,
            kind: m.kind,
            displayName: m.displayName,
            services: m.services,
            area: m.area,
            hours: m.hours,
            phone: m.phone,
            note: m.note,
            photoUrl: m.photoUrl,
            addr: m.addr,
            online: online,
            radiusKm: radiusKm ?? m.radiusKm,
            topUntil: m.topUntil);
      }
      return true;
    }
    try {
      await sb.from('mechanic_profiles').update({
        'online': online,
        if (at != null) 'cur_lat': at.latitude,
        if (at != null) 'cur_lng': at.longitude,
        if (at != null) 'cur_at': DateTime.now().toUtc().toIso8601String(),
        if (radiusKm != null) 'radius_km': radiusKm,
      }).eq('id', id);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> pushMechanicLocation(String id, LatLng at) async {
    if (!hasSupabase) return;
    try {
      await sb.from('mechanic_profiles').update({
        'cur_lat': at.latitude,
        'cur_lng': at.longitude,
        'cur_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id);
    } catch (_) {}
  }

  /// Searching orders near me that I can take (approved mechanics only).
  static Future<List<MechOrder>> openOrders(LatLng me, double km) async {
    if (!hasSupabase) {
      return [
        for (final o in Demo.openOrders)
          if (o.status == OrderStatus.searching)
            o.copyWith(distKm: kmBetween(me, o.point!))
      ];
    }
    final rows = await sb.rpc('open_orders_near', params: {
      'lat': me.latitude,
      'lng': me.longitude,
      'km': km,
    }) as List;
    return rows
        .map((r) => _order(Map<String, dynamic>.from(r as Map), me: me))
        .toList();
  }

  /// Job I accepted that is still in progress.
  static Future<MechOrder?> myActiveJob(String mechId, LatLng me) async {
    if (!hasSupabase) return null;
    final r = await sb
        .from('mechanic_orders')
        .select()
        .eq('mechanic', mechId)
        .inFilter('status',
            ['accepted', 'onTheWay', 'arrived', 'inProgress', 'completed'])
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return r == null ? null : _order(r, me: me);
  }

  static Future<List<MechOrder>> myJobsHistory(String mechId) async {
    if (!hasSupabase) return const [];
    final rows = await sb
        .from('mechanic_orders')
        .select()
        .eq('mechanic', mechId)
        .inFilter('status', ['closed', 'completed', 'cancelled'])
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map((r) => _order(r)).toList();
  }

  // ───────────────────────── Tow page ─────────────────────────

  static TowInfo? _demoTow;

  static Future<TowInfo?> myTowProfile() async {
    if (!hasSupabase) return _demoTow;
    final uid = myUid;
    if (uid == null) return null;
    final r = await sb
        .from('tow_profiles')
        .select()
        .eq('owner', uid)
        .limit(1)
        .maybeSingle();
    return r == null ? null : _tow(r, bakuCenter);
  }

  static Future<bool> saveTowProfile({
    String? id,
    required String name,
    String? truckType,
    String? area,
    required List<String> priceLines,
    String? hours,
    String? phone,
    bool available = true,
    LatLng? at,
    int? etaMin,
    int? priceFrom,
    double? priceKm,
    int? maxBikes,
  }) async {
    if (!hasSupabase) {
      _demoTow = TowInfo(
          id: id ?? 'me',
          name: name,
          distKm: 0,
          rating: 5,
          priceLines: priceLines,
          availableNow: available,
          verified: _demoSubs['tow']?.live ?? false,
          phone: phone,
          area: area,
          truckType: truckType,
          hours: hours,
          point: at,
          topUntil: _demoTow?.topUntil,
          etaMin: etaMin,
          priceFrom: priceFrom,
          priceKm: priceKm,
          maxBikes: maxBikes);
      return true;
    }
    final uid = myUid;
    if (uid == null) return false;
    try {
      final row = {
        'owner': uid,
        'name': name,
        'truck_type': truckType,
        'area': area,
        'price_lines': priceLines,
        'hours': hours,
        'phone': phone,
        'available_now': available,
        'eta_min': etaMin,
        'price_from': priceFrom,
        'price_km': priceKm,
        'max_bikes': maxBikes,
        if (at != null) 'cur_lat': at.latitude,
        if (at != null) 'cur_lng': at.longitude,
      };
      final target = id ?? (await sb.from('tow_profiles').select('id').eq('owner', uid).limit(1).maybeSingle())?['id'] as String?;
      if (target == null) {
        await sb.from('tow_profiles').insert(row);
      } else {
        await sb.from('tow_profiles').update(row).eq('id', target);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setTowAvailable(String id, bool v, {LatLng? at}) async {
    if (!hasSupabase) {
      final t = _demoTow;
      if (t != null) {
        _demoTow = TowInfo(
            etaMin: t.etaMin, priceFrom: t.priceFrom, priceKm: t.priceKm, maxBikes: t.maxBikes,
            id: t.id,
            name: t.name,
            distKm: 0,
            rating: t.rating,
            priceLines: t.priceLines,
            availableNow: v,
            verified: t.verified,
            phone: t.phone,
            area: t.area,
            truckType: t.truckType,
            hours: t.hours,
            point: t.point,
            topUntil: t.topUntil);
      }
      return true;
    }
    try {
      await sb.from('tow_profiles').update({
        'available_now': v,
        if (at != null) 'cur_lat': at.latitude,
        if (at != null) 'cur_lng': at.longitude,
      }).eq('id', id);
      return true;
    } catch (_) {
      return false;
    }
  }

  // ───────────────────────── Garage (bikes) ─────────────────────────

  static Future<List<Bike>> bikes() async {
    if (!hasSupabase) return List.of(Demo.bikes);
    final uid = myUid;
    if (uid == null) return const [];
    final rows = await sb
        .from('bikes')
        .select()
        .eq('owner', uid)
        .order('created_at');
    return [
      for (final r in rows)
        Bike(
          id: r['id'] as String,
          make: (r['make'] as String?) ?? '',
          model: (r['model'] as String?) ?? '',
          year: (r['year'] as num?)?.toInt() ?? 0,
          cc: (r['cc'] as num?)?.toInt(),
          plate: r['plate'] as String?,
          color: r['color'] as String?,
          odometerKm: (r['odometer_km'] as num?)?.toInt(),
          oilEveryKm: (r['oil_every_km'] as num?)?.toInt(),
          oilLastKm: (r['oil_last_km'] as num?)?.toInt(),
          insuranceUntil: DateTime.tryParse('${r['insurance_until']}'),
          inspectionUntil: DateTime.tryParse('${r['inspection_until']}'),
          photoUrl: r['photo_url'] as String?,
        )
    ];
  }

  static Future<PublicProfile?> publicProfile(String id) async {
    if (!hasSupabase) return Demo.profile(id);
    if (myUid == null) return null;
    final r = await sb.rpc('public_profile', params: {'p_id': id});
    if (r == null) return null;
    final m = (r as Map).cast<String, dynamic>();
    return PublicProfile(
      id: m['id'] as String,
      name: (m['name'] as String?)?.trim().isNotEmpty == true ? m['name'] as String : (m['username'] as String? ?? ''),
      role: (m['role'] as String?) ?? 'rider',
      username: m['username'] as String?,
      photoUrl: m['photo_url'] as String?,
      bio: m['bio'] as String?,
      mechanicId: m['mechanic'] as String?,
      towId: m['tow'] as String?,
      friendState: m['friend_state'] as String?,
      friends: (m['friends'] as num?)?.toInt() ?? 0,
      photos: (m['photos'] as List?)?.cast<String>() ?? const [],
      bikes: [
        for (final b in ((m['bikes'] as List?) ?? const []).cast<Map>())
          Bike(
            id: b['id'] as String,
            make: (b['make'] as String?) ?? '',
            model: (b['model'] as String?) ?? '',
            year: (b['year'] as num?)?.toInt() ?? 0,
            cc: (b['cc'] as num?)?.toInt(),
            photoUrl: b['photo_url'] as String?,
          )
      ],
    );
  }

  static String? _day(DateTime? d) =>
      d == null ? null : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Future<bool> saveBike(Bike b, {bool isNew = false}) async {
    if (!hasSupabase) {
      Demo.bikes.removeWhere((x) => x.id == b.id);
      Demo.bikes.add(b);
      return true;
    }
    try {
      final row = {
        'owner': myUid,
        'make': b.make,
        'model': b.model,
        'year': b.year,
        'cc': b.cc,
        'plate': b.plate,
        'color': b.color,
        'odometer_km': b.odometerKm,
        'oil_every_km': b.oilEveryKm,
        'oil_last_km': b.oilLastKm,
        'insurance_until': _day(b.insuranceUntil),
        'inspection_until': _day(b.inspectionUntil),
        'photo_url': b.photoUrl,
      };
      if (isNew) {
        await sb.from('bikes').insert(row);
      } else {
        await sb.from('bikes').update(row).eq('id', b.id);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> deleteBike(String id) async {
    if (!hasSupabase) {
      Demo.bikes.removeWhere((x) => x.id == id);
      return true;
    }
    try {
      await sb.from('bikes').delete().eq('id', id);
      return true;
    } catch (_) {
      return false;
    }
  }

  // ───────────────────────── Billing (Google Play) ─────────────────────────

  static final _demoSubs = <String, Subscription>{};

  static Subscription _sub(String kind, Map<String, dynamic>? r) => r == null
      ? Subscription(kind: kind)
      : Subscription(
          kind: kind,
          status: (r['status'] as String?) ?? 'none',
          paidUntil: _tn(r['paid_until']),
          autoRenew: r['auto_renew'] == true,
          trial: r['trial'] == true,
          productId: r['product_id'] as String?,
        );

  static Future<Subscription> mySubscription(String kind) async {
    if (!hasSupabase) return _demoSubs[kind] ?? Subscription(kind: kind);
    final uid = myUid;
    if (uid == null) return Subscription(kind: kind);
    final r = await sb.from('subscriptions').select().eq('owner', uid).eq('kind', kind).maybeSingle();
    return _sub(kind, r);
  }

  /// Sends a Google Play purchase token to the `billing` function, which
  /// checks it with Google and applies it.
  static Future<VerifyOutcome> verifyPurchase(String productId, String token) async {
    try {
      final res = await sb.functions.invoke('billing', body: {'action': 'verify', 'productId': productId, 'purchaseToken': token});
      final data = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : const <String, dynamic>{};
      return switch (data['status']) {
        'pending' => VerifyOutcome.pending,
        'refunded' => VerifyOutcome.refunded,
        _ => VerifyOutcome.done,
      };
    } on FunctionException catch (e, st) {
      if (e.status == 403) return VerifyOutcome.wrongAccount;
      if (e.status == 400 || e.status == 409) return VerifyOutcome.rejected;
      reportError(e, st, 'billing.verify');
      return VerifyOutcome.retry;
    } catch (e, st) {
      reportError(e, st, 'billing.verify');
      return VerifyOutcome.retry;
    }
  }

  /// Re-reads my subscriptions from Google Play (status screen refresh).
  static Future<bool> syncSubscriptions() async {
    if (!hasSupabase) return true;
    try {
      await sb.functions.invoke('billing', body: {'action': 'sync'});
      return true;
    } catch (e, st) {
      reportError(e, st, 'billing.sync');
      return false;
    }
  }

  /// Local preview: applies a purchase without a store.
  static Future<BuyResult> simulatePurchase(String productId, String? target) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final now = DateTime.now();
    DateTime plus(DateTime? from, int days) => (from != null && from.isAfter(now) ? from : now).add(Duration(days: days));
    switch (productId) {
      case PlayIds.mechanicPage || PlayIds.towPage:
        final kind = productId == PlayIds.towPage ? 'tow' : 'mechanic';
        _demoSubs[kind] = Subscription(
            kind: kind, status: 'active', trial: true, autoRenew: true, productId: productId, paidUntil: now.add(const Duration(days: 30)));
        final m = _demoMech;
        if (kind == 'mechanic' && m != null && m.status == 'unpaid') {
          _demoMech = MechProfile(
              skills: m.skills, brands: m.brands, priceFrom: m.priceFrom, yearsExp: m.yearsExp,
              id: m.id,
              status: 'approved',
              kind: m.kind,
              displayName: m.displayName,
              services: m.services,
              area: m.area,
              hours: m.hours,
              phone: m.phone,
              note: m.note,
              photoUrl: m.photoUrl,
              addr: m.addr,
              radiusKm: m.radiusKm,
              topUntil: m.topUntil);
        }
        final t = _demoTow;
        if (kind == 'tow' && t != null) {
          _demoTow = TowInfo(
              etaMin: t.etaMin, priceFrom: t.priceFrom, priceKm: t.priceKm, maxBikes: t.maxBikes,
              id: t.id,
              name: t.name,
              distKm: 0,
              rating: t.rating,
              priceLines: t.priceLines,
              availableNow: t.availableNow,
              verified: true,
              phone: t.phone,
              area: t.area,
              truckType: t.truckType,
              hours: t.hours,
              point: t.point,
              topUntil: t.topUntil);
        }
      case PlayIds.vip7 || PlayIds.vip30 || PlayIds.boost:
        final i = Demo.listings.indexWhere((x) => x.id == target);
        if (i < 0) return BuyResult.refunded;
        final e = Demo.listings[i];
        Demo.listings[i] = productId == PlayIds.boost
            ? e.copyWith(boostUntil: plus(e.boostUntil, PlayIds.boostDays), bumpedAt: now)
            : e.copyWith(vipUntil: plus(e.vipUntil, productId == PlayIds.vip30 ? 30 : 7), bumpedAt: now);
      case PlayIds.top7:
        final m = _demoMech, t = _demoTow;
        if (m != null && m.id == target) {
          _demoMech = MechProfile(
              skills: m.skills, brands: m.brands, priceFrom: m.priceFrom, yearsExp: m.yearsExp,
              id: m.id,
              status: m.status,
              kind: m.kind,
              displayName: m.displayName,
              services: m.services,
              area: m.area,
              hours: m.hours,
              phone: m.phone,
              note: m.note,
              photoUrl: m.photoUrl,
              addr: m.addr,
              online: m.online,
              radiusKm: m.radiusKm,
              topUntil: plus(m.topUntil, 7));
        } else if (t != null && t.id == target) {
          _demoTow = TowInfo(
              etaMin: t.etaMin, priceFrom: t.priceFrom, priceKm: t.priceKm, maxBikes: t.maxBikes,
              id: t.id,
              name: t.name,
              distKm: 0,
              rating: t.rating,
              priceLines: t.priceLines,
              availableNow: t.availableNow,
              verified: t.verified,
              phone: t.phone,
              area: t.area,
              truckType: t.truckType,
              hours: t.hours,
              point: t.point,
              topUntil: plus(t.topUntil, 7));
        } else {
          return BuyResult.refunded;
        }
      default:
        return BuyResult.unavailable;
    }
    return BuyResult.done;
  }

  /// Admin: suspend / restore a mechanic or tow page (restore = back to
  /// what the subscription allows).
  static Future<bool> setPageSuspended(String kind, String id, String owner, bool on) async {
    if (!hasSupabase) return true;
    try {
      if (kind == 'mechanic') {
        await sb.from('mechanic_profiles').update({
          'status': on ? 'suspended' : 'unpaid',
          if (on) 'online': false,
        }).eq('id', id);
      } else {
        await sb.from('tow_profiles').update({'suspended': on, if (on) 'verified': false}).eq('id', id);
      }
      await sb.rpc('billing_apply', params: {'o': owner});
      return await _log('${kind}_${on ? 'suspend' : 'restore'}', id);
    } catch (_) {
      return false;
    }
  }

  /// Admin: every mechanic / tow page with its subscription.
  static Future<List<Map<String, dynamic>>> adminPages() async {
    if (!hasSupabase) return const [];
    final mechs = await sb.from('mechanic_profiles').select('id,owner,display_name,status,phone,top_until,created_at').order('created_at', ascending: false).limit(200);
    final tows = await sb.from('tow_profiles').select('id,owner,name,verified,suspended,phone,top_until,created_at').order('created_at', ascending: false).limit(200);
    final subs = await sb.from('subscriptions').select('owner,kind,status,paid_until,auto_renew,trial,test');
    final byKey = {for (final s in subs) '${s['owner']}|${s['kind']}': s};
    return [
      for (final m in mechs)
        {
          'kind': 'mechanic',
          'id': m['id'],
          'owner': m['owner'],
          'name': m['display_name'],
          'phone': m['phone'],
          'suspended': m['status'] == 'suspended' || m['status'] == 'rejected',
          'top': _tn(m['top_until'])?.isAfter(DateTime.now()) == true,
          'sub': byKey['${m['owner']}|mechanic'],
        },
      for (final t in tows)
        {
          'kind': 'tow',
          'id': t['id'],
          'owner': t['owner'],
          'name': t['name'],
          'phone': t['phone'],
          'suspended': t['suspended'] == true,
          'top': _tn(t['top_until'])?.isAfter(DateTime.now()) == true,
          'sub': byKey['${t['owner']}|tow'],
        },
    ];
  }

  // ───────────────────────── Marketplace ─────────────────────────

  static Listing _listing(Map<String, dynamic> r) => Listing(
        id: r['id'] as String,
        sellerId: r['seller'] as String?,
        title: (r['title'] as String?) ?? '',
        city: (r['city'] as String?) ?? '',
        priceAzn: (r['price_azn'] as num?)?.toInt() ?? 0,
        year: (r['year'] as num?)?.toInt() ?? 0,
        mileage: (r['mileage'] as num?)?.toInt() ?? 0,
        cc: (r['cc'] as num?)?.toInt(),
        // Legacy rows: "electro" was a type before it became the engine.
        type: switch (r['type'] as String?) { 'electro' => 'scooter', final String t => t, null => 'moto' },
        engine: r['engine'] == 'electric' || r['type'] == 'electro' ? 'electric' : 'petrol',
        powerKw: (r['power_kw'] as num?)?.toDouble(),
        batteryV: (r['battery_v'] as num?)?.toInt(),
        batteryAh: (r['battery_ah'] as num?)?.toInt(),
        batteryType: r['battery_type'] as String?,
        rangeKm: (r['range_km'] as num?)?.toInt(),
        chargeHours: (r['charge_hours'] as num?)?.toDouble(),
        chargerIncluded: r['charger_included'] as bool?,
        fuelSystem: r['fuel_system'] as String?,
        strokes: (r['strokes'] as num?)?.toInt(),
        gearbox: r['gearbox'] as String?,
        powerHp: (r['power_hp'] as num?)?.toInt(),
        condition: r['condition'] as String?,
        accident: r['accident'] as bool?,
        registered: r['registered'] as bool?,
        vipUntil: _tn(r['vip_until']),
        boostUntil: _tn(r['boost_until']),
        bumpedAt: _tn(r['bumped_at']),
        inspected: r['inspected'] == true,
        blocked: r['blocked'] == true,
        desc: r['description'] as String?,
        phone: r['phone'] as String?,
        color: r['color'] as String?,
        photos: _strs(r['photos']),
        createdAt: _t(r['created_at']),
        brand: r['brand'] as String?,
        model: r['model'] as String?,
      );

  /// Motorcycle makes and models for the listing form and filter.
  static Future<List<MotoBrand>> motoCatalog() async {
    if (!hasSupabase) return Demo.motoBrands;
    final o = await _catalogRows();
    return _mapCatalog(_rows(o['b']!), _rows(o['m']!));
  }

  static Future<Map<String, Object>> _catalogRows() async {
    final res = await Future.wait([
      sb.from('moto_brands').select('id,name,popular,sort'),
      sb.from('moto_models').select('brand,name').limit(5000),
    ]);
    return {'b': res[0], 'm': res[1]};
  }

  static List<MotoBrand> _mapCatalog(List<Map<String, dynamic>> brands, List<Map<String, dynamic>> modelRows) {
    final models = <String, List<String>>{};
    for (final m in modelRows) {
      (models[m['brand'] as String] ??= []).add(m['name'] as String);
    }
    final rows = [...brands]
      ..sort((a, b) {
        final s = ((a['sort'] as num?) ?? 100).compareTo((b['sort'] as num?) ?? 100);
        return s != 0 ? s : (a['name'] as String).toLowerCase().compareTo((b['name'] as String).toLowerCase());
      });
    return [
      for (final r in rows)
        MotoBrand(
          id: r['id'] as String,
          name: r['name'] as String,
          popular: r['popular'] == true,
          models: (models[r['id']] ?? [])..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())),
        ),
    ];
  }

  /// Active VIP and boosted listings (all of them) + the newest 300.
  static Future<List<Listing>> listings() async {
    if (!hasSupabase) return List.of(Demo.listings);
    return _mapListings(await _listingRows());
  }

  static Future<List<Map<String, dynamic>>> _listingRows() async {
    final now = DateTime.now().toUtc().toIso8601String();
    final res = await Future.wait([
      sb.from('listings').select().eq('blocked', false).gt('vip_until', now).limit(200),
      sb.from('listings').select().eq('blocked', false).gt('boost_until', now).limit(300),
      sb.from('listings').select().eq('blocked', false).order('sort_at', ascending: false).limit(300),
      _loadBlocks().then((_) => const <Map<String, dynamic>>[]),
    ]);
    final byId = <String, Map<String, dynamic>>{};
    for (final r in res.expand((e) => e)) {
      byId[r['id'] as String] = r;
    }
    return byId.values.toList();
  }

  static List<Listing> _mapListings(List<Map<String, dynamic>> rows) =>
      [for (final r in rows) _listing(r)].where((l) => _shown(l.sellerId)).toList();

  // ───────────────────── Cached lists (show last, then refresh) ─────────────────────

  /// Shows the copy saved on the phone at once, then the fresh one from the
  /// server (and saves it). A failed refresh keeps the saved copy on screen.
  static Stream<T> _swr<T>(String key, Future<Object> Function() fetch, T Function(Object) map) async* {
    SharedPreferences? sp;
    try {
      sp = await SharedPreferences.getInstance();
      final raw = sp.getString('cache.$key');
      if (raw != null) yield map(jsonDecode(raw) as Object);
    } catch (_) {}
    final fresh = await fetch();
    try {
      await sp?.setString('cache.$key', jsonEncode(fresh));
    } catch (_) {}
    yield map(fresh);
  }

  static List<Map<String, dynamic>> _rows(Object o) => [for (final r in o as List) (r as Map).cast<String, dynamic>()];

  static Stream<List<Listing>> listingsLive() async* {
    if (!hasSupabase) {
      yield await listings();
      return;
    }
    await _restoreBlocks();
    yield* _swr('listings', _listingRows, (o) => _mapListings(_rows(o)));
  }

  static Stream<List<MechanicInfo>> mechanicsLive(LatLng me) =>
      hasSupabase ? _swr('mechanics', _mechRows, (o) => _mapMechs(_rows(o), me)) : Stream.fromFuture(mechanics(me));

  static Stream<List<TowInfo>> towsLive(LatLng me) =>
      hasSupabase ? _swr('tows', _towRows, (o) => _mapTows(_rows(o), me)) : Stream.fromFuture(tows(me));

  static Stream<List<MotoBrand>> motoCatalogLive() => hasSupabase
      ? _swr('catalog', _catalogRows, (o) {
          final m = (o as Map).cast<String, dynamic>();
          return _mapCatalog(_rows(m['b'] as Object), _rows(m['m'] as Object));
        })
      : Stream.fromFuture(motoCatalog());

  /// Blocked users saved on the phone, so a saved list never shows them.
  static Future<void> _restoreBlocks() async {
    final uid = myUid;
    if (uid == null || _blocksOf == uid) return;
    try {
      final sp = await SharedPreferences.getInstance();
      final saved = sp.getStringList('cache.blocks.$uid');
      if (saved != null) blocked = saved.toSet();
    } catch (_) {}
  }

  static Future<bool> saveListing(Listing l, {bool isNew = false}) async {
    if (!hasSupabase) {
      Demo.listings.removeWhere((x) => x.id == l.id);
      Demo.listings.insert(0, l);
      return true;
    }
    try {
      final row = {
        'seller': myUid,
        'title': l.title,
        'brand': l.brand,
        'model': l.model,
        'type': l.type,
        'year': l.year,
        'mileage': l.mileage,
        'engine': l.engine,
        // Specs of the other engine are cleared, not left stale.
        'power_kw': l.electric ? l.powerKw : null,
        'battery_v': l.electric ? l.batteryV : null,
        'battery_ah': l.electric ? l.batteryAh : null,
        'battery_type': l.electric ? l.batteryType : null,
        'range_km': l.electric ? l.rangeKm : null,
        'charge_hours': l.electric ? l.chargeHours : null,
        'charger_included': l.electric ? l.chargerIncluded : null,
        'cc': l.electric ? null : l.cc,
        'fuel_system': l.electric ? null : l.fuelSystem,
        'strokes': l.electric ? null : l.strokes,
        'gearbox': l.electric ? null : l.gearbox,
        'power_hp': l.electric ? null : l.powerHp,
        'condition': l.condition,
        'accident': l.accident,
        'registered': l.registered,
        'price_azn': l.priceAzn,
        'city': l.city,
        'description': l.desc,
        'phone': l.phone,
        'color': l.color,
        'photos': l.photos,
      };
      if (isNew) {
        // Client id: the "promote" offer right after posting needs it.
        await sb.from('listings').insert({'id': l.id, ...row});
      } else {
        await sb.from('listings').update(row).eq('id', l.id);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> deleteListing(String id) async {
    if (!hasSupabase) {
      Demo.listings.removeWhere((x) => x.id == id);
      return true;
    }
    try {
      await sb.from('listings').delete().eq('id', id);
      return true;
    } catch (_) {
      return false;
    }
  }

  // ───────────────────── Spare parts (mechanics) ─────────────────────

  static const _partCols = '*,m:mechanic_profiles(owner,status,display_name,phone,area)';

  static Part _part(Map<String, dynamic> r) {
    final m = (r['m'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
    return Part(
      id: r['id'] as String,
      mechanicId: r['mechanic'] as String,
      category: (r['category'] as String?) ?? 'other',
      title: (r['title'] as String?) ?? '',
      priceAzn: (r['price_azn'] as num?)?.toInt() ?? 0,
      condition: (r['condition'] as String?) ?? 'new',
      fits: r['fits'] as String?,
      desc: r['description'] as String?,
      photos: _strs(r['photos']),
      inStock: r['in_stock'] != false,
      blocked: r['blocked'] == true,
      createdAt: _t(r['created_at']),
      ownerId: m['owner'] as String?,
      mechName: m['display_name'] as String?,
      phone: m['phone'] as String?,
      area: m['area'] as String?,
    );
  }

  static Stream<List<Part>> partsLive() async* {
    if (!hasSupabase) {
      yield List.of(Demo.parts);
      return;
    }
    await _restoreBlocks();
    yield* _swr('parts', _partRows, (o) => [
          // The owner also gets own rows of a hidden page: not public, not shown.
          for (final r in _rows(o))
            if ((r['m'] as Map?)?['status'] == 'approved') _part(r)
        ].where((e) => _shown(e.ownerId)).toList());
  }

  static Future<List<Map<String, dynamic>>> _partRows() async {
    final res = await Future.wait([
      sb.from('mech_parts').select(_partCols).eq('blocked', false).order('created_at', ascending: false).limit(500),
      _loadBlocks().then((_) => const <Map<String, dynamic>>[]),
    ]);
    return res.first;
  }

  static Future<List<Part>> myParts(String mechanicId) async {
    if (!hasSupabase) return [for (final e in Demo.parts) if (e.mechanicId == mechanicId) e];
    final rows = await sb.from('mech_parts').select(_partCols).eq('mechanic', mechanicId).order('created_at', ascending: false);
    return rows.map(_part).toList();
  }

  /// Null when saved, else the text key of the error.
  static Future<String?> savePart(Part e, {bool isNew = false}) async {
    if (!hasSupabase) {
      Demo.parts.removeWhere((x) => x.id == e.id);
      Demo.parts.insert(0, e);
      return null;
    }
    try {
      final row = {
        'category': e.category,
        'title': e.title,
        'price_azn': e.priceAzn,
        'condition': e.condition,
        'fits': e.fits,
        'description': e.desc,
        'photos': e.photos,
        'in_stock': e.inStock,
      };
      if (isNew) {
        await sb.from('mech_parts').insert({'id': e.id, 'mechanic': e.mechanicId, ...row});
      } else {
        await sb.from('mech_parts').update(row).eq('id', e.id);
      }
      return null;
    } catch (err) {
      return err.toString().contains('parts_limit') ? 'partLimit' : 'errGeneric';
    }
  }

  static Future<bool> deletePart(String id) async {
    if (!hasSupabase) {
      Demo.parts.removeWhere((x) => x.id == id);
      return true;
    }
    try {
      await sb.from('mech_parts').delete().eq('id', id);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<Set<String>> favorites() async {
    final uid = myUid;
    if (uid == null) return {};
    final rows =
        await sb.from('favorites').select('listing').eq('user_id', uid);
    return {for (final r in rows) r['listing'] as String};
  }

  static Future<void> setFavorite(String listingId, bool on) async {
    final uid = myUid;
    if (uid == null) return;
    try {
      if (on) {
        await sb
            .from('favorites')
            .upsert({'listing': listingId, 'user_id': uid});
      } else {
        await sb
            .from('favorites')
            .delete()
            .eq('listing', listingId)
            .eq('user_id', uid);
      }
    } catch (_) {}
  }

  // ───────────────────────── Chats ─────────────────────────

  static final _demoChats = <String, List<ChatMsg>>{};

  /// Finds or creates a chat (server checks the two people are linked).
  /// [kind]: sos | order | listing | support. Null when not allowed / offline.
  static Future<String?> openChat(String kind, {String? ref, String? other}) async {
    if (!hasSupabase) return 'demo-$kind-${ref ?? ''}-${other ?? ''}';
    try {
      final id = await sb.rpc('open_chat', params: {'k': kind, 'ref': ref, 'other': other});
      return id as String?;
    } catch (e, st) {
      if (errorCode(e) != 'errNetwork') reportError(e, st, 'openChat');
      return null;
    }
  }

  /// My conversations, newest first; [supportInbox]: every user's support
  /// chat (admins).
  static Future<List<ChatThread>> myChats({bool supportInbox = false}) async {
    if (!hasSupabase) return const [];
    final rows = await sb.rpc('my_chats', params: {'support_inbox': supportInbox}) as List;
    await _loadBlocks();
    return [
      for (final r in rows.cast<Map>().where((r) => _shown(r['peer'] as String?)))
        ChatThread(
          id: r['id'] as String,
          kind: r['kind'] as String,
          refId: r['ref_id'] as String?,
          peerId: r['peer'] as String?,
          peerName: r['peer_name'] as String?,
          lastText: r['last_text'] as String?,
          lastSender: r['last_sender'] as String?,
          lastAt: _t(r['last_at']),
        )
    ];
  }

  /// Who I talk to in [chatId]; null for support chats (and offline).
  static Future<String?> chatPeer(String chatId) async {
    if (!hasSupabase) return null;
    try {
      final r = await sb.from('chats').select('kind,a,b').eq('id', chatId).maybeSingle();
      if (r == null || r['kind'] == 'support') return null;
      return r['a'] == myUid ? r['b'] as String? : r['a'] as String?;
    } catch (_) {
      return null;
    }
  }

  static ChatMsg msgFromRow(Map<String, dynamic> r) => ChatMsg(
        id: (r['id'] as num).toInt(),
        chatId: r['chat'] as String,
        text: '${r['text'] ?? ''}',
        senderId: r['sender'] as String?,
        at: _t(r['created_at']),
      );

  /// Last 200 messages, oldest first.
  static Future<List<ChatMsg>> chatMessages(String chatId) async {
    if (!hasSupabase) return [...?_demoChats[chatId]];
    final rows = await sb
        .from('chat_messages')
        .select()
        .eq('chat', chatId)
        .order('id', ascending: false)
        .limit(200);
    return rows.reversed.map(msgFromRow).toList();
  }

  /// Null on success, else an l10n error key.
  static Future<String?> sendMessage(String chatId, String text) async {
    final t = text.trim();
    if (t.isEmpty) return null;
    final body = t.length > 2000 ? t.substring(0, 2000) : t;
    if (!hasSupabase) {
      final list = _demoChats.putIfAbsent(chatId, () => []);
      list.add(ChatMsg(id: list.length + 1, chatId: chatId, text: body, senderId: myUid, at: DateTime.now()));
      return null;
    }
    try {
      await sb.from('chat_messages').insert({'chat': chatId, 'sender': myUid, 'text': body});
      return null;
    } catch (e, st) {
      final code = errorCode(e);
      if (code == 'errGeneric') reportError(e, st, 'sendMessage');
      return code;
    }
  }

  // ───────────────────────── Blocked users ─────────────────────────

  /// People I blocked: their listings, comments, forum posts and chats are
  /// hidden here, and the server stops messages between us.
  static Set<String> blocked = {};
  static String? _blocksOf;

  static bool _shown(String? author) => author == null || !blocked.contains(author);

  /// Loads my block list once per signed-in user.
  static Future<void> _loadBlocks() async {
    final uid = myUid;
    if (!hasSupabase || uid == null || _blocksOf == uid) return;
    try {
      final rows = await sb.from('user_blocks').select('blocked');
      blocked = {for (final r in rows) r['blocked'] as String};
      _blocksOf = uid;
      SharedPreferences.getInstance().then((sp) => sp.setStringList('cache.blocks.$uid', blocked.toList())).ignore();
    } catch (e, st) {
      reportError(e, st, 'loadBlocks');
    }
  }

  static Future<bool> isBlocked(String userId) async {
    await _loadBlocks();
    return blocked.contains(userId);
  }

  static Future<bool> blockUser(String userId, bool v) async {
    if (!hasSupabase) {
      v ? blocked.add(userId) : blocked.remove(userId);
      return true;
    }
    try {
      if (v) {
        await sb.from('user_blocks').upsert({'blocker': myUid, 'blocked': userId});
        blocked.add(userId);
      } else {
        await sb.from('user_blocks').delete().eq('blocker', myUid!).eq('blocked', userId);
        blocked.remove(userId);
      }
      return true;
    } catch (e, st) {
      reportError(e, st, 'blockUser');
      return false;
    }
  }

  /// (id, name) of the people I blocked, newest first.
  static Future<List<(String, String)>> myBlocks() async {
    if (!hasSupabase) return [for (final id in blocked) (id, '—')];
    final rows = await sb.rpc('my_blocks') as List;
    return [for (final r in rows.cast<Map>()) (r['id'] as String, (r['name'] as String?) ?? '—')];
  }

  // ───────────────────────── Listing comments ─────────────────────────

  static final _demoComments = <String, List<ListingComment>>{};

  static Future<List<ListingComment>> listingComments(String listingId) async {
    if (!hasSupabase) return [...?_demoComments[listingId]];
    final rows = await sb.rpc('listing_comments_of', params: {'l': listingId}) as List;
    await _loadBlocks();
    return [
      for (final r in rows.cast<Map>().where((r) => _shown(r['author'] as String?)))
        ListingComment(
          id: r['id'] as String,
          text: '${r['text'] ?? ''}',
          authorId: r['author'] as String?,
          authorName: r['author_name'] as String?,
          at: _t(r['created_at']),
        )
    ];
  }

  /// Null on success, else an l10n error key.
  static Future<String?> addComment(String listingId, String text) async {
    final t = text.trim();
    if (t.isEmpty) return null;
    final body = t.length > 1000 ? t.substring(0, 1000) : t;
    if (!hasSupabase) {
      _demoComments.putIfAbsent(listingId, () => []).add(
          ListingComment(id: nid(), text: body, authorId: myUid, authorName: 'Me', at: DateTime.now()));
      return null;
    }
    try {
      await sb.from('listing_comments').insert({'listing': listingId, 'author': myUid, 'text': body});
      return null;
    } catch (e, st) {
      final code = errorCode(e);
      if (code == 'errGeneric') reportError(e, st, 'addComment');
      return code;
    }
  }

  static Future<bool> deleteComment(String listingId, String id) async {
    if (!hasSupabase) {
      _demoComments[listingId]?.removeWhere((c) => c.id == id);
      return true;
    }
    try {
      final rows = await sb.from('listing_comments').delete().eq('id', id).select('id');
      return rows.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  // ───────────────────────── Forum ─────────────────────────

  /// Me as a forum author (local preview has no account).
  static String get forumMe => myUid ?? 'demo-me';

  static ForumPost _post(Map r) => ForumPost(
    id: r['id'] as String,
    cat: (r['cat'] as String?) ?? 'other',
    title: '${r['title'] ?? ''}',
    body: '${r['body'] ?? ''}',
    authorId: r['author'] as String?,
    authorName: r['author_name'] as String?,
    ustaPage: r['author_usta'] as String?,
    bike: r['bike'] as String?,
    bestReply: r['best_reply'] as String?,
    photos: _strs(r['photos']),
    votes: (r['votes'] as num?)?.toInt() ?? 0,
    replies: (r['replies'] as num?)?.toInt() ?? 0,
    myVote: (r['my_vote'] as num?)?.toInt() ?? 0,
    ustaReplied: r['usta_replied'] == true,
    at: _t(r['created_at']),
  );

  /// Feed: newest or top, optional category / search / my posts.
  static Future<List<ForumPost>> forumFeed({String? cat, String q = '', String sort = 'new', bool mine = false}) async {
    if (!hasSupabase) {
      final s = q.toLowerCase();
      final list = [
        for (final p in _ForumDemo.posts)
          if ((cat == null || p.cat == cat) &&
              (!mine || p.authorId == forumMe) &&
              (s.isEmpty || '${p.title} ${p.body}'.toLowerCase().contains(s)))
            p,
      ];
      list.sort(sort == 'top' ? (a, b) => b.votes.compareTo(a.votes) : (a, b) => b.at.compareTo(a.at));
      return list;
    }
    final rows =
        await sb.rpc('forum_feed', params: {'p_cat': cat, 'p_q': q.trim().isEmpty ? null : q.trim(), 'p_sort': sort, 'p_mine': mine})
            as List;
    await _loadBlocks();
    return rows.cast<Map>().map(_post).where((p) => _shown(p.authorId)).toList();
  }

  static Future<ForumPost?> forumPost(String id) async {
    if (!hasSupabase) return _ForumDemo.posts.where((p) => p.id == id).firstOrNull;
    final rows = await sb.rpc('forum_feed', params: {'p_id': id}) as List;
    return rows.isEmpty ? null : _post(rows.first as Map);
  }

  /// Answers of a post, oldest first.
  static Future<List<ForumReply>> forumThread(String postId) async {
    if (!hasSupabase) return [...?_ForumDemo.replies[postId]];
    final rows = await sb.rpc('forum_thread', params: {'p': postId}) as List;
    await _loadBlocks();
    return [
      for (final r in rows.cast<Map>().where((r) => _shown(r['author'] as String?)))
        ForumReply(
          id: r['id'] as String,
          parent: r['parent'] as String?,
          authorId: r['author'] as String?,
          authorName: r['author_name'] as String?,
          ustaPage: r['author_usta'] as String?,
          text: '${r['text'] ?? ''}',
          votes: (r['votes'] as num?)?.toInt() ?? 0,
          myVote: (r['my_vote'] as num?)?.toInt() ?? 0,
          at: _t(r['created_at']),
        ),
    ];
  }

  /// New post ([id] null) or an edit of mine. Null on success, else an
  /// l10n error key.
  static Future<String?> saveForumPost({
    String? id,
    required String cat,
    required String title,
    required String body,
    String? bike,
    List<String> photos = const [],
  }) async {
    final row = {
      'cat': cat,
      'title': title.trim(),
      'body': body.trim(),
      'bike': (bike?.trim().isEmpty ?? true) ? null : bike!.trim(),
      'photos': photos.where((u) => u.startsWith('http')).take(3).toList(),
    };
    if (!hasSupabase) {
      final i = _ForumDemo.posts.indexWhere((p) => p.id == id);
      final cur = i < 0 ? null : _ForumDemo.posts[i];
      final p = ForumPost(
        id: id ?? nid(),
        cat: cat,
        title: row['title'] as String,
        body: row['body'] as String,
        bike: row['bike'] as String?,
        authorId: forumMe,
        authorName: 'Me',
        photos: row['photos'] as List<String>,
        votes: cur?.votes ?? 0,
        replies: cur?.replies ?? 0,
        bestReply: cur?.bestReply,
        at: cur?.at ?? DateTime.now(),
      );
      i < 0 ? _ForumDemo.posts.insert(0, p) : _ForumDemo.posts[i] = p;
      return null;
    }
    try {
      if (id == null) {
        await sb.from('forum_posts').insert({...row, 'author': myUid});
      } else {
        await sb.from('forum_posts').update(row).eq('id', id);
      }
      return null;
    } catch (e, st) {
      final code = errorCode(e);
      if (code == 'errGeneric') reportError(e, st, 'saveForumPost');
      return code;
    }
  }

  static Future<bool> deleteForumPost(String id) async {
    if (!hasSupabase) {
      _ForumDemo.posts.removeWhere((p) => p.id == id);
      return true;
    }
    try {
      final rows = await sb.from('forum_posts').delete().eq('id', id).select('id');
      return rows.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Null on success, else an l10n error key.
  static Future<String?> addForumReply(String postId, String text, {String? parent}) async {
    final t = text.trim();
    if (t.isEmpty) return null;
    final body = t.length > 400 ? t.substring(0, 400) : t;
    if (!hasSupabase) {
      _ForumDemo.replies
          .putIfAbsent(postId, () => [])
          .add(ForumReply(id: nid(), text: body, parent: parent, authorId: forumMe, authorName: 'Me', at: DateTime.now()));
      final i = _ForumDemo.posts.indexWhere((p) => p.id == postId);
      if (i >= 0) _ForumDemo.posts[i] = _ForumDemo.posts[i].copyWith(replies: _ForumDemo.posts[i].replies + 1);
      return null;
    }
    try {
      await sb.from('forum_replies').insert({'post': postId, 'parent': parent, 'author': myUid, 'text': body});
      return null;
    } catch (e, st) {
      final code = errorCode(e);
      if (code == 'errGeneric') reportError(e, st, 'addForumReply');
      return code;
    }
  }

  static Future<bool> deleteForumReply(String postId, String id) async {
    if (!hasSupabase) {
      _ForumDemo.replies[postId]?.removeWhere((r) => r.id == id || r.parent == id);
      return true;
    }
    try {
      final rows = await sb.from('forum_replies').delete().eq('id', id).select('id');
      return rows.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// ▲ 1 / ▼ -1 / clear 0 on a post ('post') or an answer ('reply').
  /// Returns the new score, null when it failed.
  static Future<int?> forumVote(String target, String kind, int v) async {
    if (!hasSupabase) return null; // the UI already shows the local result
    try {
      return (await sb.rpc('forum_vote', params: {'t': target, 'k': kind, 'v': v}) as num?)?.toInt();
    } catch (e, st) {
      if (errorCode(e) == 'errGeneric') reportError(e, st, 'forumVote');
      return null;
    }
  }

  /// The post author marks an answer as the best one.
  static Future<bool> markBestReply(String postId, String replyId) async {
    if (!hasSupabase) {
      final i = _ForumDemo.posts.indexWhere((p) => p.id == postId);
      if (i >= 0) _ForumDemo.posts[i] = _ForumDemo.posts[i].copyWith(bestReply: replyId);
      return true;
    }
    try {
      final rows = await sb.from('forum_posts').update({'best_reply': replyId}).eq('id', postId).select('id');
      return rows.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  // ───────────────────────── Activity ─────────────────────────

  static Future<List<ActivityItem>> activity() async {
    final uid = myUid;
    if (uid == null) return const [];
    final sos = await sb
        .from('sos_events')
        .select('id,problem_id,problem_ids,status,created_at')
        .eq('sender', uid)
        .order('created_at', ascending: false)
        .limit(50);
    final orders = await sb
        .from('mechanic_orders')
        .select(
            'id,problem_id,problem_ids,status,created_at,price_final,price_approx')
        .eq('rider', uid)
        .order('created_at', ascending: false)
        .limit(50);
    List<String> probs(Map r) {
      final l = _strs(r['problem_ids']);
      return l.isEmpty ? ['${r['problem_id'] ?? 'other'}'] : l;
    }

    final items = [
      for (final r in sos)
        ActivityItem(
            id: r['id'] as String,
            kind: 'sos',
            problems: probs(r),
            status: '${r['status']}',
            at: _t(r['created_at'])),
      for (final r in orders)
        ActivityItem(
            id: r['id'] as String,
            kind: 'order',
            problems: probs(r),
            status: '${r['status']}',
            at: _t(r['created_at']),
            price: (r['price_final'] as num?)?.toInt()),
    ]..sort((a, b) => b.at.compareTo(a.at));
    return items;
  }

  // ───────────────────────── Admin ─────────────────────────

  static Future<Map<String, int>> adminStats() async {
    if (!hasSupabase) {
      return {'users': 0, 'sos24': 0, 'orders24': 0, 'online': 0, 'paying': 0, 'trial': 0, 'payIssue': 0, 'vip': 0, 'sales30': 0, 'refunds30': 0, 'complaints': 0};
    }
    final res = await sb.rpc('admin_stats');
    final m = Map<String, dynamic>.from(res as Map);
    return m.map((k, v) => MapEntry(k, (v as num?)?.toInt() ?? 0));
  }

  static Future<bool> _log(String action, String ref) async {
    try {
      await sb
          .from('admin_logs')
          .insert({'admin': myUid, 'action': action, 'ref': ref});
    } catch (_) {}
    return true;
  }

  static Future<List<AppUser>> users(String q) async {
    if (!hasSupabase) return const [];
    var query = sb.from('profiles').select();
    final s = q.trim().replaceAll(RegExp(r'[,()%@]'), '');
    if (s.isNotEmpty) {
      query = query.or('name.ilike.%$s%,phone.ilike.%$s%,username.ilike.%$s%');
    }
    final rows = await query.order('created_at', ascending: false).limit(100);
    return [
      for (final r in rows)
        AppUser(
          id: r['id'] as String,
          name: (r['name'] as String?) ?? '',
          phone: (r['phone'] as String?) ?? '',
          username: (r['username'] as String?) ?? '',
          role: (r['role'] as String?) ?? 'rider',
          blocked: r['blocked'] == true,
          isAdmin: r['is_admin'] == true,
          createdAt: _t(r['created_at']),
        )
    ];
  }

  static Future<bool> setBlocked(String userId, bool v) async {
    if (!hasSupabase) return true;
    try {
      await sb.from('profiles').update({'blocked': v}).eq('id', userId);
      return await _log(v ? 'block' : 'unblock', userId);
    } catch (_) {
      return false;
    }
  }

  static Future<List<Listing>> adminListings() async {
    if (!hasSupabase) return List.of(Demo.listings);
    final rows = await sb
        .from('listings')
        .select()
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map(_listing).toList();
  }

  /// [vip]: true = 7 days of VIP from now (support / goodwill), false = off.
  /// Returns null on success, otherwise the reason (shown to the admin).
  static Future<String?> moderateListing(String id, {bool? blocked, bool? vip, bool? inspected}) async {
    if (!hasSupabase) return null;
    try {
      final rows = await sb.from('listings').update({
        if (blocked != null) 'blocked': blocked,
        if (vip != null) 'vip_until': vip ? DateTime.now().toUtc().add(const Duration(days: 7)).toIso8601String() : null,
        if (inspected != null) 'inspected': inspected,
      }).eq('id', id).select('id');
      // RLS turns a disallowed update into "0 rows" rather than an error.
      if (rows.isEmpty) return _noRows;
      await _log('listing_moderate', id);
      return null;
    } catch (e) {
      return _reason(e);
    }
  }

  /// Admin: delete a listing for good (photos stay in storage).
  static Future<String?> adminDeleteListing(String id) async {
    if (!hasSupabase) {
      Demo.listings.removeWhere((x) => x.id == id);
      return null;
    }
    try {
      final rows = await sb.from('listings').delete().eq('id', id).select('id');
      if (rows.isEmpty) return _noRows;
      await _log('listing_delete', id);
      return null;
    } catch (e) {
      return _reason(e);
    }
  }

  static const _noRows = 'no rows changed: not an admin in the database, or schema.sql not re-run';
  static String _reason(Object e) => e is PostgrestException ? e.message : '$e';

  static Future<List<Complaint>> complaints() async {
    if (!hasSupabase) return const [];
    final rows = await sb
        .from('complaints')
        .select()
        .eq('status', 'open')
        .order('created_at', ascending: false)
        .limit(100);
    return [
      for (final r in rows)
        Complaint(
          id: r['id'] as String,
          refType: (r['ref_type'] as String?) ?? '',
          refId: (r['ref_id'] as String?) ?? '',
          text: (r['text'] as String?) ?? '',
          status: (r['status'] as String?) ?? 'open',
          at: _t(r['created_at']),
        )
    ];
  }

  static Future<bool> resolveComplaint(String id) async {
    if (!hasSupabase) return true;
    try {
      await sb.from('complaints').update({'status': 'closed'}).eq('id', id);
      return await _log('complaint_close', id);
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>> appSetting(String key) async {
    if (!hasSupabase) return {};
    try {
      final r = await sb
          .from('app_settings')
          .select('value')
          .eq('key', key)
          .maybeSingle();
      final v = r?['value'];
      return v is Map ? Map<String, dynamic>.from(v) : {};
    } catch (_) {
      return {};
    }
  }

  static Future<bool> saveAppSetting(String key, Map<String, dynamic> v) async {
    if (!hasSupabase) return true;
    try {
      await sb.from('app_settings').upsert({'key': key, 'value': v});
      return await _log('settings_$key', key);
    } catch (_) {
      return false;
    }
  }
}

/// Is the PostgREST error a "function not found" (schema not migrated)?
bool isMissingRpc(Object e) =>
    e is PostgrestException && (e.code == 'PGRST202' || e.code == '42883');

/// Local preview forum (the examples of forum.html).
class _ForumDemo {
  static DateTime _ago(int min) => DateTime.now().subtract(Duration(minutes: min));
  static final posts = <ForumPost>[
    ForumPost(
      id: 'p1',
      cat: 'repair',
      authorName: 'Tural',
      bike: 'Haojue 110',
      title: Demo.tr('Moped soyuq havada işə düşmür', 'Мопед не заводится в холод', 'Moped won\'t start in the cold'),
      body: Demo.tr('Səhərlər 10–15 dəqiqə basıram, ancaq sonra işləyir. Şam yenidir. Nə ola bilər?', 'По утрам кручу стартер 10–15 минут, потом заводится. Свеча новая. В чём дело?', 'Mornings I crank it for 10–15 minutes before it starts. New spark plug. What could it be?'),
      votes: 14,
      replies: 2,
      bestReply: 'c1',
      ustaReplied: true,
      at: _ago(35),
    ),
    ForumPost(
      id: 'p2',
      cat: 'route',
      authorName: 'Nihad',
      bike: 'KTM Duke 390',
      title: Demo.tr('Həftəsonu Quba yolu: kim gəlir?', 'На выходных в Губу: кто едет?', 'Weekend ride to Quba: who\'s in?'),
      body: Demo.tr('Şənbə 08:00-da Sumqayıt dairəsindən çıxırıq. Qrup halında, sürət 90–100.', 'В субботу в 08:00 стартуем от сумгаитского круга. Группой, скорость 90–100.', 'Saturday 08:00 from the Sumqayit roundabout. As a group, 90–100 km/h.'),
      votes: 22,
      replies: 1,
      at: _ago(120),
    ),
    ForumPost(
      id: 'p3',
      cat: 'parts',
      authorName: 'Leyla',
      bike: 'Honda PCX 125',
      title: Demo.tr('PCX üçün orijinal əyləc kolodkası haradan?', 'Где купить оригинальные колодки для PCX?', 'Where to get original brake pads for a PCX?'),
      body: Demo.tr('Bakıda orijinal kolodka satan yer bilən var?', 'Кто знает, где в Баку продают оригинальные колодки?', 'Anyone know a shop in Baku with original pads?'),
      votes: 6,
      replies: 1,
      ustaReplied: true,
      at: _ago(300),
    ),
    ForumPost(
      id: 'p4',
      cat: 'question',
      authorName: 'Murad',
      bike: 'Yamaha MT-07',
      title: Demo.tr('Zənciri nə qədər tez-tez yağlamaq lazımdır?', 'Как часто смазывать цепь?', 'How often should I lube the chain?'),
      body: Demo.tr('Gündə 40–50 km sürürəm, şəhər içi.', 'Езжу 40–50 км в день, по городу.', 'I ride 40–50 km a day, in the city.'),
      votes: 9,
      at: _ago(600),
    ),
  ];
  static final replies = <String, List<ForumReply>>{
    'p1': [
      ForumReply(
        id: 'c1',
        authorName: 'Kamran Usta',
        ustaPage: 'm1',
        text: Demo.tr('Karbüratorda jiklyor tutulub, ya da hava qapağı (choke) işləmir. Karbüratoru təmizlətmək lazımdır, 15–20 dəqiqəlik işdir.', 'Забит жиклёр в карбюраторе или не работает подсос. Нужно почистить карбюратор, работы на 15–20 минут.', 'A clogged carb jet or a choke that doesn\'t work. Get the carburettor cleaned, it\'s a 15–20 minute job.'),
        votes: 11,
        at: _ago(20),
      ),
      ForumReply(
        id: 'c2',
        parent: 'c1',
        authorName: 'Kamran',
        text: Demo.tr('Məndə də eyni idi, karbüratoru təmizlətdim, düzəldi.', 'У меня было то же самое, почистил карбюратор, всё прошло.', 'Same here, had the carb cleaned and it was fixed.'),
        votes: 4,
        at: _ago(12),
      ),
    ],
    'p2': [ForumReply(id: 'c3', authorName: 'Orxan', text: Demo.tr('Mən varam, GS ilə gələcəm.', 'Я в деле, буду на GS.', 'I\'m in, coming on my GS.'), votes: 3, at: _ago(90))],
    'p3': [
      ForumReply(
        id: 'c4',
        authorName: 'Elvin Moto',
        ustaPage: 'm2',
        text: Demo.tr('Bizdə var, həm orijinal, həm analoq. Gəlin, yerində taxarıq.', 'У нас есть и оригинал, и аналог. Приезжайте, поставим на месте.', 'We have both original and aftermarket. Come by and we\'ll fit them.'),
        votes: 5,
        at: _ago(250),
      ),
    ],
  };
}
