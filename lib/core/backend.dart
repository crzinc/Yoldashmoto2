import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'geo.dart';
import 'telemetry.dart';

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

/// Accounts are username + password. Supabase Auth needs an e-mail, so the
/// username maps to a synthetic one (requires Email provider ON and
/// "Confirm email" OFF in Supabase Auth).
String usernameToEmail(String username) => '${normalizeUsername(username)}@users.yoldashmoto.app';

/// Legacy accounts (before usernames) signed up with their phone number.
String phoneToEmail(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  return '$digits@phone.yoldashmoto.app';
}

String normalizeUsername(String raw) => raw.trim().toLowerCase().replaceFirst(RegExp(r'^@'), '');

/// 3–24 chars: latin letters, digits, "_" and "." — with at least one
/// letter, so a username can never be mistaken for a phone number at login.
bool isValidUsername(String raw) {
  final u = normalizeUsername(raw);
  return RegExp(r'^[a-z0-9_.]{3,24}$').hasMatch(u) && RegExp(r'[a-z]').hasMatch(u);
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
  if (s.contains('rate_limit')) return 'errRateLimit';
  if (e is AuthException) {
    if (s.contains('invalid login') || s.contains('invalid_credentials')) {
      return 'errBadCredentials';
    }
    if (s.contains('already registered') || s.contains('already exists')) {
      return 'errUsernameTaken';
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
  if (s.contains('username_taken')) return 'errUsernameTaken';
  if (s.contains('bad_username')) return 'errUsername';
  if (s.contains('chat_closed')) return 'errChatClosed';
  if (s.contains('ride_full')) return 'errRideFull';
  if (s.contains('ridenotfound')) return 'errRideNotFound';
  if (s.contains('blocked') || s.contains('forbidden') || s.contains('42501')) {
    return 'errForbidden';
  }
  return 'errGeneric';
}

class Backend {
  // ───────────────────────── Auth ─────────────────────────

  /// Creates the account and signs in. The profile row is created by the
  /// server (handle_new_user trigger); [ensureProfileRow] is a fallback.
  static Future<Map<String, dynamic>?> signUp(String username, String password,
      {String name = '', String? phone, String role = 'rider', String riding = 'personal', String lang = 'az'}) async {
    if (!hasSupabase) return null;
    final u = normalizeUsername(username);
    final p = (phone == null || phone.trim().isEmpty) ? null : normalizePhone(phone);
    final res = await sb.auth.signUp(
      email: usernameToEmail(u),
      password: password,
      data: {'username': u, 'name': name, 'phone': p, 'role': role, 'riding': riding, 'lang': lang},
    );
    var user = res.user;
    if (res.session == null) {
      user = (await sb.auth.signInWithPassword(email: usernameToEmail(u), password: password)).user;
    }
    return ensureProfileRow(userId: user?.id, username: u, phone: p, name: name, role: role, riding: riding);
  }

  /// Sign in with a username — or, for accounts created before usernames,
  /// with the phone number they registered with.
  static Future<Map<String, dynamic>?> signIn(String login, String password) async {
    if (!hasSupabase) return null;
    final looksLikePhone = RegExp(r'^[+\d\s()-]{7,}$').hasMatch(login.trim()) && isValidPhone(login);
    if (looksLikePhone) {
      try {
        final res = await sb.auth.signInWithPassword(email: phoneToEmail(normalizePhone(login)), password: password);
        return await ensureProfileRow(userId: res.user?.id);
      } on AuthException catch (e) {
        // Digits-only usernames (allowed before) look like phone numbers.
        if (errorCode(e) != 'errBadCredentials' || !RegExp(r'^[a-z0-9_.]{3,24}$').hasMatch(normalizeUsername(login))) {
          rethrow;
        }
      }
    }
    final res = await sb.auth.signInWithPassword(email: usernameToEmail(login), password: password);
    return ensureProfileRow(userId: res.user?.id, username: normalizeUsername(login));
  }

  static Future<bool> usernameAvailable(String username) async {
    if (!hasSupabase) return true;
    try {
      return await sb.rpc('username_available', params: {'u': normalizeUsername(username)}) != false;
    } catch (_) {
      return true; // the unique index still guards sign-up
    }
  }

  /// Answers of the first Google / Apple sign-in. Throws `username_taken`.
  static Future<void> finishSetup({required String username, required String name, String? phone, required String riding}) async {
    if (!hasSupabase) return;
    await sb.rpc('finish_setup', params: {
      'p_username': normalizeUsername(username),
      'p_name': name,
      'p_phone': phone ?? '',
      'p_riding': riding,
    });
  }

  /// Signed-in user changes their own password.
  static Future<void> changePassword(String newPassword) async {
    await sb.auth.updateUser(UserAttributes(password: newPassword));
  }

  /// Admin sets a temporary password for a user (support flow).
  static Future<bool> adminResetPassword(String userId, String password) async {
    try {
      final res = await sb.functions.invoke('admin-reset-password', body: {'user_id': userId, 'password': password});
      return res.status == 200;
    } catch (e, st) {
      reportError(e, st, 'adminResetPassword');
      return false;
    }
  }

  /// auth.users exists after signUp but public.profiles does not until we
  /// insert it. Returns the profile row (role / is_admin are server truth).
  static Future<Map<String, dynamic>?> ensureProfileRow({
    required String? userId,
    String? username,
    String? phone,
    String name = '',
    String role = 'rider',
    String riding = 'personal',
  }) async {
    if (!hasSupabase || userId == null) return null;
    try {
      final existing =
          await sb.from('profiles').select().eq('id', userId).maybeSingle();
      if (existing != null) return existing;
      // Fallback for projects where the sign-up trigger is not installed.
      await sb.from('profiles').insert({
        'id': userId,
        'username': username,
        'name': name.isNotEmpty ? name : (username ?? phone ?? '—'),
        'phone': phone,
        'role': role == 'admin' ? 'rider' : role,
        'riding_type': riding,
      });
      return await sb.from('profiles').select().eq('id', userId).maybeSingle();
    } catch (e, st) {
      reportError(e, st, 'ensureProfileRow');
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
    } catch (e, st) {
      reportError(e, st, 'updateProfile');
      return false;
    }
  }

  /// Coarse last-known position (~100 m) so the server can push SOS alerts
  /// to nearby riders while their app is closed. Visible only to the owner.
  static Future<void> updateLastLocation(LatLng p) async {
    double r(double v) => (v * 1000).roundToDouble() / 1000;
    await updateProfile({
      'last_lat': r(p.latitude),
      'last_lng': r(p.longitude),
      'last_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Server copy: an SOS or crash alert reaches these contacts through the app.
  static Future<bool> saveEmergencyContacts(List<String> phones) =>
      updateProfile({'emergency_contacts': phones.map(normalizePhone).take(5).toList()});

  static Future<void> saveDeviceToken(String token) async {
    if (myUid == null) return;
    try {
      await sb.rpc('register_device', params: {'t': token, 'platform': defaultTargetPlatform.name});
    } catch (e, st) {
      reportError(e, st, 'saveDeviceToken');
    }
  }

  static Future<void> deleteDeviceToken(String token) async {
    if (myUid == null) return;
    try {
      await sb.from('device_tokens').delete().eq('token', token);
    } catch (_) {}
  }

  /// GDPR erasure via the delete-user Edge Function (service_role).
  /// [appleCode] lets it also revoke the Sign in with Apple token.
  static Future<bool> deleteAccount({String? appleCode}) async {
    if (!hasSupabase) return true;
    if (myUid == null) return false;
    try {
      final res = await sb.functions.invoke('delete-user', body: {if (appleCode != null) 'apple_code': appleCode});
      return res.status == 200;
    } catch (e, st) {
      reportError(e, st, 'deleteAccount');
      return false;
    }
  }

  // ───────────────────────── SOS ─────────────────────────

  /// [id] is generated on the device so a retry after a timeout (or from
  /// the offline outbox) can never create a duplicate SOS.
  static Future<String?> insertSos({
    required String id,
    required List<String> problemIds,
    required LatLng point,
    String? comment,
    String? landmark,
    bool canMove = true,
    bool auto = false,
    List<String> photos = const [],
  }) async {
    if (!hasSupabase) return null;
    try {
      await sb.from('sos_events').insert({
          'id': id,
          'sender': myUid,
          'problem_id': problemIds.first,
          'problem_ids': problemIds,
          // Limits of sos_text_chk: a long geocoder address must not sink an SOS.
          'comment': (comment?.isEmpty ?? true) ? null : _cut(comment!, 500),
          'landmark': (landmark?.isEmpty ?? true) ? null : _cut(landmark!, 200),
          'can_move': canMove,
          'photos': photos.where((u) => u.startsWith('http')).toList(),
          'geom': ewkt(point),
          'auto': auto,
        }).timeout(const Duration(seconds: 10));
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow; // already stored by an earlier attempt
    }
    return id;
  }

  static String _cut(String s, int max) => s.length <= max ? s : s.substring(0, max);

  /// "I'm coming" on someone else's SOS — atomic + idempotent server-side.
  /// 'ok' = joined, 'closed' = SOS no longer open, 'taken' = another
  /// mechanic / tow is already coming, null = network error.
  static Future<String?> respondToSos(String sosId) async {
    if (!hasSupabase) return 'ok';
    try {
      final r = await sb.rpc('sos_respond', params: {'s': sosId});
      return r is String ? r : 'closed';
    } catch (e, st) {
      if (errorCode(e) != 'errNetwork') reportError(e, st, 'respondToSos');
      return null;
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
    } catch (e, st) {
      reportError(e, st, 'closeSos');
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
  /// False when the server refused (e.g. the repair already started).
  static Future<bool> releaseOrder(String id, String reason) async {
    if (!hasSupabase) return true;
    try {
      return await sb.rpc('release_order', params: {'o': id, 'reason': reason}) == true;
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
    final ext = name.split('.').last.toLowerCase();
    final type = switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' || 'heif' => 'image/heic',
      _ => 'image/jpeg',
    };
    await sb.storage.from(bucket).uploadBinary(path, Uint8List.fromList(bytes),
        fileOptions: FileOptions(upsert: true, contentType: type));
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

  /// SOS older than this is not sent from the outbox: the rider has most
  /// likely sorted it out, and stale alerts send helpers to empty places.
  static const outboxMaxAge = Duration(minutes: 60);

  /// Outbox entry (JSON). The id is the SOS id used for the insert.
  static String encodeSosOp({
    required String id,
    required List<String> problemIds,
    required LatLng point,
    String? comment,
    String? landmark,
    bool canMove = true,
    bool auto = false,
    DateTime? at,
  }) =>
      jsonEncode({
        'v': 2,
        'id': id,
        'at': (at ?? DateTime.now()).toUtc().toIso8601String(),
        'p': problemIds,
        'lat': point.latitude,
        'lng': point.longitude,
        'c': comment ?? '',
        if (landmark != null && landmark.isNotEmpty) 'lm': landmark,
        'mv': canMove,
        'auto': auto,
      });

  /// Parses an outbox entry; also accepts the legacy
  /// `sos|<ids>|<lat>|<lng>|<comment>` format. Null = unreadable.
  static SosOp? decodeSosOp(String op) {
    try {
      if (op.startsWith('{')) {
        final m = jsonDecode(op) as Map<String, dynamic>;
        return SosOp(
          id: m['id'] as String,
          at: DateTime.parse(m['at'] as String),
          problemIds: (m['p'] as List).cast<String>(),
          point: LatLng((m['lat'] as num).toDouble(), (m['lng'] as num).toDouble()),
          comment: m['c'] as String? ?? '',
          landmark: m['lm'] as String?,
          // Entries written before 'mv' existed: a crash SOS means "can't move".
          canMove: m['mv'] as bool? ?? m['auto'] != true,
          auto: m['auto'] == true,
        );
      }
      final parts = op.split('|');
      if (parts.first != 'sos' || parts.length < 5) return null;
      return SosOp(
        id: nid(),
        at: null,
        problemIds: parts[1].split(','),
        point: LatLng(double.parse(parts[2]), double.parse(parts[3])),
        comment: parts.sublist(4).join('|'),
      );
    } catch (_) {
      return null;
    }
  }

  /// Sends SOS created while offline. Returns the number flushed.
  static Future<int> flushOfflineQueue(Ref ref) async {
    if (!hasSupabase || myUid == null) return 0;
    final pending = List.of(ref.read(offlineQueueProvider));
    final queue = ref.read(offlineQueueProvider.notifier);
    var sent = 0;
    for (final raw in pending) {
      final op = decodeSosOp(raw);
      if (op == null || (op.at != null && DateTime.now().difference(op.at!) > outboxMaxAge)) {
        queue.remove(raw);
        continue;
      }
      try {
        await insertSos(
          id: op.id,
          problemIds: op.problemIds,
          point: op.point,
          comment: op.comment,
          landmark: op.landmark,
          canMove: op.canMove,
          auto: op.auto,
        );
        queue.remove(raw);
        sent++;
      } on PostgrestException catch (e, st) {
        queue.remove(raw); // rejected by the database: retrying cannot help
        reportError(e, st, 'flushOfflineQueue');
      } catch (_) {
        break; // offline / server unreachable — retry on next resume
      }
    }
    return sent;
  }

  /// Removes a not-yet-sent SOS (closed by the rider while offline).
  static bool dropQueuedSos(OfflineQueueN queue, String id) =>
      queue.removeWhere((raw) => decodeSosOp(raw)?.id == id);
}

class SosOp {
  final String id;
  final DateTime? at;
  final List<String> problemIds;
  final LatLng point;
  final String comment;
  final String? landmark;
  final bool canMove;
  final bool auto;
  const SosOp({
    required this.id,
    required this.at,
    required this.problemIds,
    required this.point,
    this.comment = '',
    this.landmark,
    this.canMove = true,
    this.auto = false,
  });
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

  /// Removes matching entries; true if any were removed.
  bool removeWhere(bool Function(String op) test) {
    final next = state.where((e) => !test(e)).toList();
    if (next.length == state.length) return false;
    state = next;
    return true;
  }
  void clear() => state = [];
}

final favoritesProvider = StateProvider<Set<String>>((_) => {});
