import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'geo.dart';

bool get hasSupabase {
  try {
    Supabase.instance.client;
    return true;
  } catch (_) {
    return false;
  }
}

SupabaseClient get sb => Supabase.instance.client;
String? get myUid => hasSupabase ? sb.auth.currentUser?.id : null;

/// Full UUID v4 — Supabase columns are uuid typed.
String nid() => const Uuid().v4();

/// Phone+password auth without SMS cost: phone maps to a synthetic email.
/// Requires Email provider ON and "Confirm email" OFF in Supabase Auth.
String phoneToEmail(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  return '$digits@phone.yoldashmoto.app';
}

/// Normalizes Azerbaijani numbers to E.164 (+994XXXXXXXXX).
String normalizePhone(String raw) {
  var d = raw.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('00')) d = d.substring(2);
  if (d.startsWith('0') && d.length == 10) d = '994${d.substring(1)}';
  if (d.length == 9) d = '994$d';
  return '+$d';
}

bool isValidPhone(String raw) {
  final d = normalizePhone(raw).replaceAll('+', '');
  return d.length >= 11 && d.length <= 15;
}

/// Maps Supabase/network exceptions to a stable error code that the UI
/// translates (never show raw exception text to users).
String errorCode(Object e) {
  final s = e.toString().toLowerCase();
  if (e is AuthException) {
    if (s.contains('invalid login') || s.contains('invalid_credentials')) {
      return 'errBadCredentials';
    }
    if (s.contains('already registered') || s.contains('already exists')) {
      return 'errPhoneTaken';
    }
    if (s.contains('password')) return 'errWeakPassword';
    if (s.contains('rate') || s.contains('too many')) return 'errRateLimit';
  }
  if (s.contains('socket') ||
      s.contains('network') ||
      s.contains('failed host lookup') ||
      s.contains('timeout') ||
      s.contains('connection')) {
    return 'errNetwork';
  }
  if (s.contains('blocked') || s.contains('forbidden') || s.contains('42501')) {
    return 'errForbidden';
  }
  return 'errGeneric';
}

class Backend {
  // ───────────────────────── Auth ─────────────────────────

  static Future<void> signUp(String phone, String password,
      {String name = '', String role = 'rider', String riding = 'personal'}) async {
    if (!hasSupabase) return;
    final p = normalizePhone(phone);
    final res = await sb.auth.signUp(
      email: phoneToEmail(p),
      password: password,
      data: {'phone': p, 'name': name, 'role': role},
    );
    await ensureProfileRow(
        userId: res.user?.id, phone: p, name: name, role: role, riding: riding);
  }

  static Future<Map<String, dynamic>?> signIn(
      String phone, String password) async {
    if (!hasSupabase) return null;
    final p = normalizePhone(phone);
    final res = await sb.auth.signInWithPassword(
      email: phoneToEmail(p),
      password: password,
    );
    return ensureProfileRow(userId: res.user?.id, phone: p);
  }

  /// auth.users exists after signUp but public.profiles does not until we
  /// insert it. Returns the profile row (role / is_admin are server truth).
  static Future<Map<String, dynamic>?> ensureProfileRow({
    required String? userId,
    required String phone,
    String name = '',
    String role = 'rider',
    String riding = 'personal',
  }) async {
    if (!hasSupabase || userId == null) return null;
    try {
      final existing =
          await sb.from('profiles').select().eq('id', userId).maybeSingle();
      if (existing != null) return existing;
      await sb.from('profiles').insert({
        'id': userId,
        'name': name.isEmpty ? phone : name,
        'phone': phone,
        'role': role == 'admin' ? 'rider' : role,
        'riding_type': riding,
      });
      return await sb.from('profiles').select().eq('id', userId).maybeSingle();
    } catch (_) {
      return null;
    }
  }

  static Future<void> signOut() async {
    if (!hasSupabase) return;
    try {
      await sb.auth.signOut();
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> fetchProfile() async {
    final uid = myUid;
    if (uid == null) return null;
    try {
      return await sb.from('profiles').select().eq('id', uid).maybeSingle();
    } catch (_) {
      return null;
    }
  }

  /// Own profile patch. Privileged columns (is_admin/blocked) are never
  /// sent; guard_profile_privs trigger rejects them server-side anyway.
  static Future<bool> updateProfile(Map<String, dynamic> patch) async {
    final uid = myUid;
    if (uid == null) return !hasSupabase;
    patch.remove('is_admin');
    patch.remove('blocked');
    if (patch.isEmpty) return true;
    try {
      await sb.from('profiles').update(patch).eq('id', uid);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// GDPR erasure via the delete-user Edge Function (service_role).
  static Future<bool> deleteAccount() async {
    if (!hasSupabase) return true;
    if (myUid == null) return false;
    try {
      final res = await sb.functions.invoke('delete-user', body: {});
      return res.status == 200;
    } catch (_) {
      return false;
    }
  }

  // ───────────────────────── SOS ─────────────────────────

  static Future<String?> insertSos({
    required List<String> problemIds,
    required LatLng point,
    String? comment,
    String? landmark,
    bool canMove = true,
    List<String> photos = const [],
  }) async {
    if (!hasSupabase) return null;
    final row = await sb
        .from('sos_events')
        .insert({
          'sender': myUid,
          'problem_id': problemIds.first,
          'problem_ids': problemIds,
          'comment': (comment?.isEmpty ?? true) ? null : comment,
          'landmark': (landmark?.isEmpty ?? true) ? null : landmark,
          'can_move': canMove,
          'photos': photos.where((u) => u.startsWith('http')).toList(),
          'geom': ewkt(point),
          'status': 'active',
        })
        .select('id')
        .maybeSingle()
        .timeout(const Duration(seconds: 10));
    return row?['id'] as String?;
  }

  /// "I'm coming" on someone else's SOS — atomic + idempotent server-side.
  static Future<bool> respondToSos(String sosId) async {
    if (!hasSupabase) return true;
    try {
      await sb.rpc('respond_to_sos', params: {'s': sosId});
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Withdraw "I'm coming" (RLS: riders may delete their own row).
  static Future<bool> unrespondSos(String sosId) async {
    if (!hasSupabase) return true;
    try {
      await sb.from('sos_responders').delete().eq('sos', sosId).eq('rider', myUid!);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> closeSos(String sosId, {bool resolved = true}) async {
    if (!hasSupabase) return true;
    try {
      await sb.rpc('close_sos', params: {'s': sosId, 'resolved': resolved});
      return true;
    } catch (_) {
      return false;
    }
  }

  // ───────────────────────── Orders ─────────────────────────

  static Future<String?> createOrder({
    required List<String> problemIds,
    required LatLng point,
    String? bikeId,
    String? bikeTitle,
    String? comment,
    String? landmark,
    int priceApprox = 15,
    double radiusKm = 10,
  }) async {
    if (!hasSupabase) return null;
    final row = await sb
        .from('mechanic_orders')
        .insert({
          'rider': myUid,
          'problem_id': problemIds.first,
          'problem_ids': problemIds,
          'bike': bikeId,
          'bike_title': bikeTitle,
          'comment': (comment?.isEmpty ?? true) ? null : comment,
          'landmark': (landmark?.isEmpty ?? true) ? null : landmark,
          'geom': ewkt(point),
          'status': 'searching',
          'price_approx': priceApprox,
          'radius_km': radiusKm,
        })
        .select('id')
        .maybeSingle()
        .timeout(const Duration(seconds: 10));
    return row?['id'] as String?;
  }

  /// First mechanic to accept wins (atomic server-side check).
  static Future<bool> claimOrder(String orderId, String mechId) async {
    if (!hasSupabase) return true;
    try {
      final res =
          await sb.rpc('claim_order', params: {'o': orderId, 'm': mechId});
      return (res as bool?) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setOrderStatus(String id, String status,
      {int? priceFinal, String? reason, double? radiusKm}) async {
    if (!hasSupabase) return true;
    try {
      await sb.from('mechanic_orders').update({
        'status': status,
        if (priceFinal != null) 'price_final': priceFinal,
        if (reason != null) 'cancel_reason': reason,
        if (radiusKm != null) 'radius_km': radiusKm,
      }).eq('id', id);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Mechanic drops an accepted order: back to `searching` for others.
  static Future<bool> releaseOrder(String id, String reason) async {
    if (!hasSupabase) return true;
    try {
      await sb.rpc('release_order', params: {'o': id, 'reason': reason});
      return true;
    } catch (_) {
      return false;
    }
  }

  // ───────────────────────── Misc ─────────────────────────

  static Future<String?> uploadPhoto(
      String bucket, String name, List<int> bytes) async {
    final uid = myUid;
    if (uid == null) return null;
    // Owner-prefixed path so delete-user can purge a user's files.
    final path = '$uid/$name';
    await sb.storage.from(bucket).uploadBinary(path, Uint8List.fromList(bytes),
        fileOptions: const FileOptions(upsert: true));
    return sb.storage.from(bucket).getPublicUrl(path);
  }

  static Future<bool> report(String refType, String refId, String text) async {
    if (!hasSupabase) return true;
    try {
      await sb.from('complaints').insert({
        'author': myUid,
        'ref_type': refType,
        'ref_id': refId,
        'text': text,
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> review({
    String? mechanicId,
    String? towId,
    String? orderId,
    required int stars,
    String? text,
    List<String> tags = const [],
  }) async {
    if (!hasSupabase) return true;
    try {
      await sb.from('reviews').insert({
        'author': myUid,
        'target_mechanic': mechanicId,
        'target_tow': towId,
        'order_id': orderId,
        'stars': stars,
        'text': (text?.isEmpty ?? true) ? null : text,
        'tags': tags,
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  // ───────────────────────── Offline outbox ─────────────────────────

  /// Queue format: `sos|<id1,id2>|<lat>|<lng>|<comment>`.
  static String encodeSosOp({
    required String problemId,
    List<String> problemIds = const [],
    required LatLng point,
    String? comment,
  }) {
    final ids = problemIds.isEmpty ? [problemId] : problemIds;
    final c = (comment ?? '').replaceAll('|', '/');
    return 'sos|${ids.join(',')}|${point.latitude}|${point.longitude}|$c';
  }

  /// Sends SOS created while offline. Returns the number flushed.
  static Future<int> flushOfflineQueue(Ref ref) async {
    if (!hasSupabase || myUid == null) return 0;
    final pending = List.of(ref.read(offlineQueueProvider));
    final queue = ref.read(offlineQueueProvider.notifier);
    var sent = 0;
    for (final op in pending) {
      final parts = op.split('|');
      if (parts.first != 'sos' || parts.length < 5) {
        queue.remove(op);
        continue;
      }
      try {
        await insertSos(
          problemIds: parts[1].split(','),
          point: LatLng(double.parse(parts[2]), double.parse(parts[3])),
          comment: parts.sublist(4).join('|'),
        );
        queue.remove(op);
        sent++;
      } catch (_) {
        break; // still offline — retry on next resume
      }
    }
    return sent;
  }
}

// ───────────────────────── In-app notifications ─────────────────────────

class AppNotif {
  final String id, title, body;
  final DateTime at;
  final String? route;
  const AppNotif(this.id, this.title, this.body, this.at, {this.route});
}

class NotifN extends StateNotifier<List<AppNotif>> {
  NotifN() : super([]);
  void push(String title, String body, {String? route}) => state = [
        AppNotif(nid(), title, body, DateTime.now(), route: route),
        ...state
      ].take(100).toList();
  void clear() => state = [];
}

final notifProvider =
    StateNotifierProvider<NotifN, List<AppNotif>>((_) => NotifN());

// ───────────────────────── Local lists ─────────────────────────

final emergencyContactsProvider = StateProvider<List<String>>((_) => []);

final offlineQueueProvider =
    StateNotifierProvider<OfflineQueueN, List<String>>((_) => OfflineQueueN());

class OfflineQueueN extends StateNotifier<List<String>> {
  OfflineQueueN([super.init = const []]);
  void enqueue(String op) => state = [...state, op];
  void remove(String op) => state = state.where((e) => e != op).toList();
  void clear() => state = [];
}

final favoritesProvider = StateProvider<Set<String>>((_) => {});
