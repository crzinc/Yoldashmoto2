import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'backend.dart';
import 'config.dart';
import 'repo.dart';
import 'telemetry.dart';

/// Product ids, exactly as created in Play Console → Monetize. The server
/// catalog (supabase/functions/billing) decides what each one grants.
class PlayIds {
  // Subscriptions (base plan "monthly", optional free-trial offer).
  static const mechanicPage = 'ym_mechanic_page';
  static const towPage = 'ym_tow_page';
  // One-time consumables.
  static const vip7 = 'ym_listing_vip_7d';
  static const vip30 = 'ym_listing_vip_30d';

  /// Boost: the listing stays above the regular feed for [boostDays]
  /// (1 ₼ in Play Console; buying again adds another month).
  static const boost = 'ym_listing_boost';
  static const boostDays = 30;
  static const top7 = 'ym_page_top_7d';

  static const subs = {mechanicPage, towPage};
  static const all = {mechanicPage, towPage, vip7, vip30, boost, top7};

  static String page(String kind) => kind == 'tow' ? towPage : mechanicPage;
}

/// What Google Play shows for a product, already localized (price + currency).
class StoreProduct {
  final String id, price;

  /// ISO-8601 length of a free trial this user can still get (e.g. "P1M").
  final String? trial;

  /// Billing period of a subscription (e.g. "P1M").
  final String? period;
  const StoreProduct({required this.id, required this.price, this.trial, this.period});
}

/// Outcome of a purchase as the UI reports it.
enum BuyResult {
  /// Verified by the server and applied.
  done,

  /// Google Play is waiting for the payment (e.g. cash); applied when it clears.
  pending,

  /// Paid, but the server could not be reached; applied on the next start.
  processing,

  /// The listing / page was gone, the money is returned.
  refunded,

  /// The purchase belongs to another YoldashMoto account.
  wrongAccount,
  canceled,
  failed,

  /// Purchases are not available on this device / build.
  unavailable,
}

/// Server answer for one purchase token (Edge Function `billing`).
enum VerifyOutcome { done, refunded, pending, retry, rejected, wrongAccount }

/// Google Play Billing: the only payment channel of the app (Android).
///
/// The app never grants anything locally. Every purchase token goes to the
/// server, which checks it with Google, applies it and finishes it
/// (consume / acknowledge). A purchase interrupted half-way (app killed,
/// no network) is delivered again by [restore] on the next start.
class PlayBilling {
  PlayBilling._();
  static final PlayBilling instance = PlayBilling._();

  /// Android build with the Play Billing client.
  static bool get native => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Offline preview (no backend): purchases are simulated locally.
  static bool get simulated => !hasSupabase;

  /// Paid features can be bought on this device.
  static bool get enabled => simulated || native;

  /// Server check of a token; replaceable in tests.
  Future<VerifyOutcome> Function(String productId, String token) verifier = Repo.verifyPurchase;

  /// Called after the server applied a purchase (refreshes cached data).
  void Function(String productId)? onApplied;

  StreamSubscription<List<PurchaseDetails>>? _sub;
  final _offers = <String, GooglePlayProductDetails>{};
  final _waiting = <String, Completer<BuyResult>>{};
  final _inFlight = <String>{};

  InAppPurchasePlatform get _iap => InAppPurchasePlatform.instance;

  /// Listens to Google Play purchase updates (idempotent).
  void start() {
    if (!native || _sub != null) return;
    InAppPurchaseAndroidPlatform.registerPlatform();
    _sub = _iap.purchaseStream.listen(_onPurchases, onError: (Object e, StackTrace st) => reportError(e, st, 'billing.stream'));
  }

  /// Re-delivers purchases that were paid but not finished on the server.
  Future<void> restore() async {
    if (!native || myUid == null) return;
    start();
    try {
      if (await _iap.isAvailable()) await _iap.restorePurchases();
    } catch (e, st) {
      reportError(e, st, 'billing.restore');
    }
  }

  /// Localized products (missing ids are not configured in Play Console).
  Future<Map<String, StoreProduct>> products() async {
    if (simulated) return _demoProducts;
    if (!native) return const {};
    start();
    if (!await _iap.isAvailable()) return const {};
    final res = await _iap.queryProductDetails(PlayIds.all);
    final out = <String, StoreProduct>{};
    for (final d in res.productDetails.whereType<GooglePlayProductDetails>()) {
      final w = d.productDetails;
      if (w.productType == ProductType.inapp) {
        _offers[d.id] = d;
        out[d.id] = StoreProduct(id: d.id, price: d.price);
        continue;
      }
      // A subscription comes once per base plan / offer. Google lists only
      // offers this user is eligible for: prefer the free trial.
      final offer = w.subscriptionOfferDetails![d.subscriptionIndex!];
      final first = offer.pricingPhases.first, last = offer.pricingPhases.last;
      final trial = first.priceAmountMicros == 0 && offer.pricingPhases.length > 1 ? first.billingPeriod : null;
      if (out[d.id] != null && (trial == null || out[d.id]!.trial != null)) continue;
      _offers[d.id] = d;
      out[d.id] = StoreProduct(id: d.id, price: last.formattedPrice, trial: trial, period: last.billingPeriod);
    }
    return out;
  }

  /// Starts the Google Play purchase sheet. [target] = the listing / page the
  /// purchase is for; Google stores it with the purchase, and the server
  /// reads it from there (never from the app).
  Future<BuyResult> buy(String productId, {String? target}) async {
    if (simulated) return Repo.simulatePurchase(productId, target);
    final uid = myUid;
    if (!native || uid == null) return BuyResult.unavailable;
    if (_offers[productId] == null) await products();
    final d = _offers[productId];
    if (d == null) return BuyResult.unavailable;
    _waiting.remove(productId)?.complete(BuyResult.canceled);
    final c = _waiting[productId] = Completer<BuyResult>();
    final param = GooglePlayPurchaseParam(productDetails: d, applicationUserName: uid, obfuscatedProfileId: target);
    var started = false;
    try {
      started = PlayIds.subs.contains(productId)
          ? await _iap.buyNonConsumable(purchaseParam: param)
          : await _iap.buyConsumable(purchaseParam: param, autoConsume: false);
    } catch (e, st) {
      reportError(e, st, 'billing.buy');
    }
    if (!started) {
      _waiting.remove(productId);
      // Usually "item already owned": an earlier payment was never finished.
      unawaited(restore());
      return BuyResult.failed;
    }
    return c.future.timeout(const Duration(minutes: 15), onTimeout: () {
      _waiting.remove(productId);
      return BuyResult.processing;
    });
  }

  /// Google Play page where the user manages / cancels a subscription.
  static Uri manageUrl(String productId) =>
      Uri.parse('https://play.google.com/store/account/subscriptions?sku=$productId&package=${AppConfig.playPackage}');

  void _resolve(String productId, BuyResult r) {
    if (productId.isEmpty) {
      // Cancel / error without a purchase: it answers the sheet that is open.
      for (final c in _waiting.values) {
        c.complete(r);
      }
      _waiting.clear();
      return;
    }
    _waiting.remove(productId)?.complete(r);
  }

  void _onPurchases(List<PurchaseDetails> list) {
    for (final p in list) {
      switch (p.status) {
        case PurchaseStatus.pending:
          _resolve(p.productID, BuyResult.pending);
        case PurchaseStatus.canceled:
          _resolve(p.productID, BuyResult.canceled);
        case PurchaseStatus.error:
          _resolve(p.productID, BuyResult.failed);
        case PurchaseStatus.purchased || PurchaseStatus.restored:
          // Restored subscriptions that the server already acknowledged are done.
          if (p.status == PurchaseStatus.restored &&
              p is GooglePlayPurchaseDetails &&
              p.billingClientPurchase.isAcknowledged &&
              PlayIds.subs.contains(p.productID)) {
            continue;
          }
          unawaited(_deliver(p));
      }
    }
  }

  Future<void> _deliver(PurchaseDetails p) async {
    final token = p.verificationData.serverVerificationData;
    if (token.isEmpty || !_inFlight.add(token)) return;
    try {
      final out = await verifier(p.productID, token);
      _resolve(p.productID, switch (out) {
        VerifyOutcome.done => BuyResult.done,
        VerifyOutcome.refunded => BuyResult.refunded,
        VerifyOutcome.pending => BuyResult.pending,
        VerifyOutcome.retry => BuyResult.processing,
        VerifyOutcome.rejected => BuyResult.failed,
        VerifyOutcome.wrongAccount => BuyResult.wrongAccount,
      });
      if (out == VerifyOutcome.done || out == VerifyOutcome.refunded) onApplied?.call(p.productID);
    } finally {
      _inFlight.remove(token);
    }
  }

  static const _demoProducts = {
    PlayIds.mechanicPage: StoreProduct(id: PlayIds.mechanicPage, price: '19,99 ₼', trial: 'P1M', period: 'P1M'),
    PlayIds.towPage: StoreProduct(id: PlayIds.towPage, price: '14,99 ₼', trial: 'P1M', period: 'P1M'),
    PlayIds.vip7: StoreProduct(id: PlayIds.vip7, price: '4,99 ₼'),
    PlayIds.vip30: StoreProduct(id: PlayIds.vip30, price: '14,99 ₼'),
    PlayIds.boost: StoreProduct(id: PlayIds.boost, price: '1,00 ₼'),
    PlayIds.top7: StoreProduct(id: PlayIds.top7, price: '7,99 ₼'),
  };
}
