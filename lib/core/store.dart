import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'backend.dart';
import 'geo.dart';
import 'l10n.dart';
import 'models.dart';
import 'play_billing.dart';
import 'prefs.dart';
import 'repo.dart';

// ───────────────────────── Settings ─────────────────────────

class Settings {
  final String lang;
  final ThemeMode themeMode;
  final double sosRadiusKm;
  final bool visibleOnMap, crashOn;
  const Settings({
    this.lang = 'az',
    this.themeMode = ThemeMode.system,
    this.sosRadiusKm = 5,
    this.visibleOnMap = true,
    this.crashOn = true,
  });
  Settings copyWith({
    String? lang,
    ThemeMode? themeMode,
    double? sosRadiusKm,
    bool? visibleOnMap,
    bool? crashOn,
  }) =>
      Settings(
        lang: lang ?? this.lang,
        themeMode: themeMode ?? this.themeMode,
        sosRadiusKm: sosRadiusKm ?? this.sosRadiusKm,
        visibleOnMap: visibleOnMap ?? this.visibleOnMap,
        crashOn: crashOn ?? this.crashOn,
      );
}

/// Local-first settings, mirrored to the profile row when signed in.
class SettingsN extends StateNotifier<Settings> {
  SettingsN([super.init = const Settings()]);

  void setLang(String v) {
    state = state.copyWith(lang: v);
    Prefs.setStr(Prefs.lang, v);
    Backend.updateProfile({'lang': v});
  }

  void setTheme(ThemeMode v) {
    state = state.copyWith(themeMode: v);
    Prefs.setStr(Prefs.theme, v.name);
  }

  void setRadius(double v) {
    state = state.copyWith(sosRadiusKm: v);
    Prefs.setDouble(Prefs.radius, v);
    Backend.updateProfile({'sos_radius_km': v.round()});
  }

  void toggleVisible(bool v) {
    state = state.copyWith(visibleOnMap: v);
    Prefs.setBool(Prefs.visible, v);
    Backend.updateProfile({'visible_on_map': v});
  }

  /// Server profile values after login on a new device (no write-back).
  void applyServer({double? radius, bool? visible, bool? crash}) {
    state = state.copyWith(sosRadiusKm: radius, visibleOnMap: visible, crashOn: crash);
    if (radius != null) Prefs.setDouble(Prefs.radius, radius);
    if (visible != null) Prefs.setBool(Prefs.visible, visible);
    if (crash != null) Prefs.setBool(Prefs.crashOn, crash);
  }

  void toggleCrash(bool v) {
    state = state.copyWith(crashOn: v);
    Prefs.setBool(Prefs.crashOn, v);
    Backend.updateProfile({'crash_on': v});
  }
}

final settingsProvider =
    StateNotifierProvider<SettingsN, Settings>((_) => SettingsN());
final l10nProvider =
    Provider<L10n>((ref) => L10n(ref.watch(settingsProvider).lang));

const sosRadii = [2.0, 5.0, 10.0, 25.0];

// ───────────────────────── Session ─────────────────────────

class Session {
  final bool loggedIn;
  final UserRole role;
  final bool isAdmin;

  /// First Google / Apple sign-in: nickname and motorcycle not answered yet.
  final bool needsSetup;
  const Session(
      {this.loggedIn = false, this.role = UserRole.rider, this.isAdmin = false, this.needsSetup = false});
  Session copyWith({bool? loggedIn, UserRole? role, bool? isAdmin, bool? needsSetup}) => Session(
        loggedIn: loggedIn ?? this.loggedIn,
        role: role ?? this.role,
        isAdmin: isAdmin ?? this.isAdmin,
        needsSetup: needsSetup ?? this.needsSetup,
      );
  bool get isProvider => role == UserRole.mechanic || role == UserRole.tow;
}

class SessionN extends StateNotifier<Session> {
  SessionN([super.init = const Session()]);
  void login(UserRole r, {bool admin = false, bool setup = false}) {
    state = state.copyWith(loggedIn: true, role: r, isAdmin: admin, needsSetup: setup);
    Prefs.setBool(Prefs.loggedIn, true);
    Prefs.setStr(Prefs.role, r.name);
  }

  void logout() {
    state = const Session();
    Prefs.setBool(Prefs.loggedIn, false);
  }

  void setupDone() => state = state.copyWith(needsSetup: false);

  void setRole(UserRole r) {
    state = state.copyWith(role: r);
    Prefs.setStr(Prefs.role, r.name);
    Backend.updateProfile({'role': r.name});
  }
}

final sessionProvider =
    StateNotifierProvider<SessionN, Session>((_) => SessionN());

UserRole roleFrom(String? v) => UserRole.values.firstWhere(
    (e) => e.name == v && e != UserRole.admin,
    orElse: () => UserRole.rider);

// ───────────────────────── Profile ─────────────────────────

final profileNameProvider = StateProvider<String>((_) => '');
final profilePhoneProvider = StateProvider<String>((_) => '');
final profileUsernameProvider = StateProvider<String>((_) => '');
final profileRidingProvider = StateProvider<String>((_) => 'personal');
final profilePhotoProvider = StateProvider<String?>((_) => null);
final profileBioProvider = StateProvider<String>((_) => '');

/// Photos on my page (up to [maxProfilePhotos]), newest first.
final profileGalleryProvider = StateProvider<List<String>>((_) => const []);
const maxProfilePhotos = 12;

/// Somebody's page; null = hidden (blocked, deleted) or not available.
final publicProfileProvider =
    FutureProvider.autoDispose.family<PublicProfile?, String>((ref, id) => Repo.publicProfile(id));

// ───────────────────────── Location ─────────────────────────

/// Precise device location (null until first fix / no permission).
final locationProvider = StateProvider<LatLng?>((_) => null);

/// Whether location permission is granted (drives map hints).
final locationDeniedProvider = StateProvider<bool>((_) => false);

/// ~1 km grid snapping so list providers don't refetch on every GPS tick.
final coarseLocationProvider = Provider<LatLng>((ref) {
  final p = ref.watch(locationProvider);
  if (p == null) return bakuCenter;
  double r(double v) => (v * 100).roundToDouble() / 100;
  return LatLng(r(p.latitude), r(p.longitude));
});

/// Best-known location right now (precise if available).
LatLng hereOf(WidgetRef ref) =>
    ref.read(locationProvider) ?? ref.read(coarseLocationProvider);

// ───────────────────────── Directory / market ─────────────────────────

final mechanicsProvider = StreamProvider<List<MechanicInfo>>(
    (ref) => Repo.mechanicsLive(ref.watch(coarseLocationProvider)));

final towProvider = StreamProvider<List<TowInfo>>(
    (ref) => Repo.towsLive(ref.watch(coarseLocationProvider)));

final listingsProvider =
    StreamProvider<List<Listing>>((ref) => Repo.listingsLive());

/// Spare parts of every public mechanic page, newest first.
final partsProvider = StreamProvider<List<Part>>((ref) => Repo.partsLive());

/// The signed-in mechanic's own parts (sold and hidden ones too).
final myPartsProvider = FutureProvider<List<Part>>((ref) async {
  final mp = await ref.watch(myMechProvider.future);
  return mp == null ? const [] : Repo.myParts(mp.id);
});

void refreshParts(WidgetRef ref) {
  ref.invalidate(partsProvider);
  ref.invalidate(myPartsProvider);
}

/// Motorcycle makes and models; loaded once per app run.
final motoCatalogProvider = StreamProvider<List<MotoBrand>>((ref) => Repo.motoCatalogLive());

final bikesProvider = FutureProvider<List<Bike>>((ref) {
  ref.watch(sessionProvider.select((s) => s.loggedIn));
  return Repo.bikes();
});

final selectedBikeProvider = StateProvider<String?>((_) => null);

final activityProvider =
    FutureProvider.autoDispose<List<ActivityItem>>((ref) => Repo.activity());

// ───────────────────────── SOS ─────────────────────────

/// Open SOS events within my radius; realtime inserts are merged in.
class SosFeedN extends StateNotifier<List<SosEvent>> {
  final Ref ref;
  SosFeedN(this.ref) : super(const []);
  bool loading = false;
  bool _again = false; // area / radius changed while a load was running

  Future<void> load() async {
    if (loading) {
      _again = true;
      return;
    }
    loading = true;
    try {
      do {
        _again = false;
        final me = ref.read(coarseLocationProvider);
        final km = ref.read(settingsProvider).sosRadiusKm;
        state = (await Repo.nearbySos(me, km)).where((e) => !_takenForMe(e)).toList();
      } while (_again);
    } catch (_) {
      // keep last known list
    } finally {
      loading = false;
    }
  }

  /// Another mechanic / tow is already on the way: not for me any more.
  bool _takenForMe(SosEvent e) => e.takenFor(helperKind(ref), myUid);

  void upsert(SosEvent e) {
    final i = state.indexWhere((x) => x.id == e.id);
    if (!e.open || _takenForMe(e)) {
      state = state.where((x) => x.id != e.id).toList();
    } else if (i < 0) {
      state = [e, ...state].take(100).toList();
    } else {
      state = [...state]..[i] = e;
    }
  }

  void bumpResponders(String sosId) {
    state = [
      for (final e in state)
        if (e.id == sosId)
          e.copyWith(
              responders: e.responders + 1, status: SosStatus.responded)
        else
          e
    ];
  }

  void remove(String id) => state = state.where((e) => e.id != id).toList();
}

/// How I come to an SOS: 'mechanic' (approved page), 'tow' (public page)
/// or null (rider). The server decides the same way (helper_kind).
String? helperKind(Ref ref) => helperKindOf(ref.read(myMechProvider).valueOrNull, ref.read(myTowProvider).valueOrNull);

String? helperKindOf(MechProfile? mp, TowInfo? t) {
  if (mp?.approved == true) return 'mechanic';
  if (t != null && t.verified && !t.suspended) return 'tow';
  return null;
}

final sosFeedProvider =
    StateNotifierProvider<SosFeedN, List<SosEvent>>((ref) => SosFeedN(ref));

/// The SOS I sent (open), restored from server on start.
final mySosProvider = StateProvider<SosEvent?>((_) => null);

/// SOS ids I've responded to ("I'm coming").
final respondedSosProvider = StateProvider<Set<String>>((_) => {});

// ───────────────────────── Orders ─────────────────────────

/// Rider's live mechanic order.
final myOrderProvider = StateProvider<MechOrder?>((_) => null);

/// Mechanic: own profile (any status).
final myMechProvider = FutureProvider<MechProfile?>((ref) {
  ref.watch(sessionProvider.select((s) => (s.loggedIn, s.role)));
  return Repo.myMechanicProfile();
});

/// Mechanic: online toggle (mirrors server `online`).
final mechOnlineProvider = StateProvider<bool>((_) => false);

/// Mechanic: incoming searching orders near me.
final openOrdersProvider = FutureProvider.autoDispose<List<MechOrder>>((ref) async {
  final mp = await ref.watch(myMechProvider.future);
  if (mp == null || !mp.approved) return const [];
  if (!ref.watch(mechOnlineProvider)) return const [];
  return Repo.openOrders(ref.watch(coarseLocationProvider), mp.radiusKm);
});

/// Mechanic: job in progress.
final activeJobProvider = StateProvider<MechOrder?>((_) => null);

// ───────────────────────── Payments (Google Play) ─────────────────────────

/// My subscription for a paid page ('mechanic' | 'tow').
final subscriptionProvider = FutureProvider.family<Subscription, String>((ref, kind) {
  ref.watch(sessionProvider.select((s) => s.loggedIn));
  return Repo.mySubscription(kind);
});

/// Closed testing: app_settings('free_mode') opens every page without a
/// subscription (server side) and hides payments here.
final freeModeProvider = FutureProvider<bool>((ref) async {
  ref.watch(sessionProvider.select((s) => s.loggedIn));
  // No Google Play here (iOS, web): never show a paywall or prices. The App
  // Store allows no payment path inside the app other than its own IAP.
  if (!PlayBilling.enabled) return true;
  return (await Repo.appSetting('free_mode'))['on'] == true;
});

/// Paid placement can be bought: always outside free mode; in free mode
/// only admins see it, so real purchases (e.g. a 1 ₼ boost) can be tested
/// in production while everything stays free for everyone else.
final paymentsVisibleProvider = Provider<bool>((ref) {
  if (!PlayBilling.enabled) return false;
  final free = ref.watch(freeModeProvider).valueOrNull ?? true;
  return !free || ref.watch(sessionProvider.select((s) => s.isAdmin));
});

/// Localized Google Play products (empty when purchases are unavailable).
final storeProductsProvider = FutureProvider<Map<String, StoreProduct>>((_) => PlayBilling.instance.products());

/// Reloads what a purchase of [productId] changed.
void refreshAfterPurchase(void Function(ProviderOrFamily) invalidate, String productId) {
  if (PlayIds.subs.contains(productId)) {
    invalidate(subscriptionProvider);
    invalidate(myMechProvider);
    invalidate(myTowProvider);
    invalidate(mechanicsProvider);
    invalidate(towProvider);
  } else if (productId == PlayIds.top7) {
    invalidate(myMechProvider);
    invalidate(myTowProvider);
    invalidate(mechanicsProvider);
    invalidate(towProvider);
  } else {
    invalidate(listingsProvider);
  }
}

/// Tow operator: own page.
final myTowProvider = FutureProvider<TowInfo?>((ref) {
  ref.watch(sessionProvider.select((s) => (s.loggedIn, s.role)));
  return Repo.myTowProfile();
});

// ───────────────────────── Crash ─────────────────────────

final crashAlertProvider = StateProvider<bool>((_) => false);
