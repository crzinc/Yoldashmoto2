import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/play_billing.dart';
import '../core/repo.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

/// Opens the subscription page of a paid profile ('mechanic' | 'tow').
void openBilling(BuildContext context, String kind) => context.push('/billing/$kind');

/// "1 month", "7 days"… from an ISO-8601 period such as P1M / P7D / P1W.
String periodText(L10n l, String iso) {
  final m = RegExp(r'^P(\d+)([DWMY])$').firstMatch(iso);
  if (m == null) return iso;
  final n = int.parse(m.group(1)!);
  return l.n(switch (m.group(2)) { 'D' => 'pDays', 'W' => 'pWeeks', 'Y' => 'pYears', _ => 'pMonths' }, n);
}

/// "/ month" for a billing period.
String perPeriod(L10n l, String? iso) => switch (iso) { 'P1Y' => l.t('perYear'), 'P1W' => l.t('perWeek'), _ => l.t('perMonth') };

/// Tells the user how a purchase ended. Returns true when it was applied.
bool reportBuyResult(BuildContext context, L10n l, BuyResult r) {
  final msg = switch (r) {
    BuyResult.done => null,
    BuyResult.canceled => null,
    BuyResult.pending => l.t('payPending'),
    BuyResult.processing => l.t('payProcessing'),
    BuyResult.refunded => l.t('payRefunded'),
    BuyResult.wrongAccount => l.t('payWrongAccount'),
    BuyResult.unavailable => l.t('payUnavailable'),
    BuyResult.failed => l.t('payFailed'),
  };
  if (msg != null) ymToast(context, msg);
  return r == BuyResult.done;
}

/// Opens the Google Play subscription center for [productId].
Future<void> openPlaySubscriptions(String productId) =>
    launchUrl(PlayBilling.manageUrl(productId), mode: LaunchMode.externalApplication);

// ═════════════════════════ Page subscription ═════════════════════════

/// Self-serve page opening: subscribe in Google Play (free trial for new
/// subscribers when the offer exists) and the mechanic / tow page goes
/// public at once — no admin review. Shows the status afterwards.
class SubscriptionScreen extends ConsumerStatefulWidget {
  final String kind;
  const SubscriptionScreen({super.key, required this.kind});
  @override
  ConsumerState<SubscriptionScreen> createState() => _SubscriptionState();
}

class _SubscriptionState extends ConsumerState<SubscriptionScreen> {
  bool busy = false, justOpened = false, syncing = false;

  String get _productId => PlayIds.page(widget.kind);

  @override
  void initState() {
    super.initState();
    // Fresh state from Google (renewals / cancels made in the Play app).
    Future.microtask(() => _sync(quiet: true));
  }

  void _refresh() => refreshAfterPurchase(ref.invalidate, _productId);

  Future<void> _sync({bool quiet = false}) async {
    if (syncing) return;
    setState(() => syncing = true);
    await PlayBilling.instance.restore();
    final ok = await Repo.syncSubscriptions();
    if (!mounted) return;
    setState(() => syncing = false);
    _refresh();
    if (!quiet) ymToast(context, ref.read(l10nProvider).t(ok ? 'payStatusFresh' : 'errNetwork'));
  }

  Future<void> _subscribe() async {
    final l = ref.read(l10nProvider);
    HapticFeedback.mediumImpact();
    setState(() => busy = true);
    final r = await PlayBilling.instance.buy(_productId);
    if (!mounted) return;
    setState(() => busy = false);
    _refresh();
    if (reportBuyResult(context, l, r)) {
      HapticFeedback.heavyImpact();
      setState(() => justOpened = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final async = ref.watch(subscriptionProvider(widget.kind));
    final products = ref.watch(storeProductsProvider);
    final product = products.valueOrNull?[_productId];
    final sub = async.valueOrNull;
    final Widget body;
    final free = ref.watch(freeModeProvider);
    if (free.valueOrNull ?? false) {
      body = YmEmpty(l.t('freeModeBody'), icon: Icons.celebration_rounded);
    } else if (sub == null || free.isLoading) {
      body = async.hasError
          ? YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: _refresh)
          : const Center(child: YmSpinner());
    } else if (justOpened) {
      body = _Opened(kind: widget.kind, sub: sub);
    } else if (sub.live && sub.productId != null) {
      body = _Manage(sub: sub, product: product, syncing: syncing, onSync: () => _sync());
    } else {
      body = _Paywall(
        kind: widget.kind,
        sub: sub,
        product: product,
        loading: products.isLoading,
        busy: busy,
        syncing: syncing,
        onSubscribe: _subscribe,
        onRestore: () => _sync(),
      );
    }
    return YmScaffold(title: l.t('billTitle_${widget.kind}'), body: body);
  }
}

class _Paywall extends ConsumerWidget {
  final String kind;
  final Subscription sub;
  final StoreProduct? product;
  final bool loading, busy, syncing;
  final VoidCallback onSubscribe, onRestore;
  const _Paywall({
    required this.kind,
    required this.sub,
    required this.product,
    required this.loading,
    required this.busy,
    required this.syncing,
    required this.onSubscribe,
    required this.onRestore,
  });
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final pr = product;
    final trial = pr?.trial;
    final price = pr == null ? null : '${pr.price} ${perPeriod(l, pr.period)}';
    return ListView(padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.sm, YmSpace.page, YmSpace.xl), children: [
      if (sub.status == 'on_hold' || sub.status == 'paused')
        Padding(
          padding: const EdgeInsets.only(bottom: YmSpace.md),
          child: YmNotice(l.t('billOnHold'), tone: YmTone.warn),
        )
      else if (sub.live)
        // Legacy free period from before Google Play subscriptions.
        Padding(
          padding: const EdgeInsets.only(bottom: YmSpace.md),
          child: YmNotice(l.f('billLegacy', {'date': l.day(sub.paidUntil!)}), tone: YmTone.info),
        )
      else if (sub.status != 'none')
        Padding(
          padding: const EdgeInsets.only(bottom: YmSpace.md),
          child: YmNotice(l.t('billExpired'), tone: YmTone.warn),
        ),
      Container(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
        decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l.t(trial != null ? 'billFreeKicker' : 'billKicker'), style: TextStyle(color: p.onAccent, fontWeight: FontWeight.w700, letterSpacing: .5)),
          const SizedBox(height: 4),
          Text(trial != null ? l.f('billTrialHero', {'period': periodText(l, trial)}) : (price ?? l.t('billTitle_$kind')),
              style: ymDisplay(context, 36, color: p.onAccent)),
          const SizedBox(height: 8),
          Text(l.t('billHeroSub_$kind'), style: TextStyle(color: p.onAccent, fontSize: 15, height: 1.35)),
          if (trial != null && price != null) ...[
            const SizedBox(height: 10),
            Text(l.f('billThenPrice', {'price': price}), style: TextStyle(color: p.onAccent, fontWeight: FontWeight.w700)),
          ],
        ]),
      ),
      const SizedBox(height: YmSpace.lg),
      for (final k in ['billPoint1', 'billPoint2', 'billPoint3', 'billPoint4'])
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.check_circle_rounded, size: 20, color: p.ok),
            const SizedBox(width: 10),
            Expanded(child: Text(l.t(k), style: const TextStyle(fontSize: 14.5, height: 1.35))),
          ]),
        ),
      const SizedBox(height: YmSpace.md),
      if (!PlayBilling.enabled)
        YmNotice(l.t('payUnavailable'), tone: YmTone.neutral)
      else if (pr == null && !loading)
        YmNotice(l.t('payNotConfigured'), tone: YmTone.warn)
      else ...[
        YmBtn(
          trial != null ? l.f('billCtaTrial', {'period': periodText(l, trial)}) : l.f('billCta', {'price': price ?? ''}),
          kind: YmBtnKind.accent,
          block: true,
          busy: busy || loading,
          onTap: busy || loading ? null : onSubscribe,
        ),
        const SizedBox(height: 10),
        Text(l.t(trial != null ? 'billFineTrial' : 'billFine'),
            textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: p.muted, height: 1.35)),
      ],
      if (PlayBilling.native)
        Center(
          child: TextButton(
            onPressed: syncing ? null : onRestore,
            child: Text(l.t('payRestore'), style: TextStyle(color: p.muted)),
          ),
        ),
      Center(
        child: TextButton(
          onPressed: () => context.canPop() ? context.pop() : context.go('/map'),
          child: Text(l.t('billLater'), style: TextStyle(color: p.muted)),
        ),
      ),
    ]);
  }
}

class _Opened extends ConsumerWidget {
  final String kind;
  final Subscription sub;
  const _Opened({required this.kind, required this.sub});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    return ListView(padding: const EdgeInsets.all(YmSpace.page), children: [
      const SizedBox(height: 32),
      Center(child: Icon(Icons.check_circle_rounded, size: 72, color: p.ok)),
      const SizedBox(height: 16),
      Text(l.t('billOpened_$kind'), textAlign: TextAlign.center, style: context.text.headlineSmall),
      const SizedBox(height: 8),
      if (sub.trial && sub.paidUntil != null)
        Text(l.f('billFreeUntil', {'date': l.day(sub.paidUntil!)}), textAlign: TextAlign.center, style: TextStyle(color: p.muted, fontSize: 15)),
      const SizedBox(height: 28),
      YmBtn(l.t(kind == 'mechanic' ? 'billGoWork' : 'billGoMap'), kind: YmBtnKind.accent, block: true,
          onTap: () => context.go(kind == 'mechanic' ? '/work' : '/map')),
    ]);
  }
}

/// Live subscription: status, next renewal, Google Play management.
class _Manage extends ConsumerWidget {
  final Subscription sub;
  final StoreProduct? product;
  final bool syncing;
  final VoidCallback onSync;
  const _Manage({required this.sub, required this.product, required this.syncing, required this.onSync});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final until = sub.paidUntil!;
    final status = sub.trial && sub.status == 'active' ? 'trial' : sub.status;
    final price = product == null ? null : '${product!.price} ${perPeriod(l, product!.period)}';
    return ListView(padding: const EdgeInsets.all(YmSpace.page), children: [
      Row(children: [
        YmBadge(l.t('billSt_$status'), tone: switch (status) {
          'grace' => YmTone.warn,
          'canceled' => YmTone.neutral,
          _ => YmTone.success,
        }),
      ]),
      const SizedBox(height: YmSpace.md),
      if (sub.paymentIssue)
        YmNotice(l.t('billGrace'), tone: YmTone.warn)
      else if (sub.ending)
        YmNotice(l.f('billEnding', {'date': l.day(until)}), tone: YmTone.info),
      YmSection(children: [
        YmRow(
          icon: Icons.event_available_outlined,
          title: sub.ending ? l.t('billEnds') : (sub.trial ? l.t('billFreeTill') : l.t('billNext')),
          value: l.day(until),
        ),
        if (price != null) YmRow(icon: Icons.payments_outlined, title: l.t('billPrice'), value: price),
        YmRow(icon: Icons.shop_outlined, title: l.t('billPaidVia'), value: 'Google Play'),
      ]),
      const SizedBox(height: YmSpace.lg),
      if (PlayBilling.native && sub.productId != null)
        YmBtn(sub.paymentIssue ? l.t('billFixPayment') : l.t(sub.ending ? 'billResume' : 'billManage'),
            kind: sub.paymentIssue || sub.ending ? YmBtnKind.accent : YmBtnKind.ghost,
            block: true,
            onTap: () => openPlaySubscriptions(sub.productId!)),
      const SizedBox(height: 8),
      YmBtn(l.t('payRefresh'), kind: YmBtnKind.ghost, block: true, busy: syncing, onTap: syncing ? null : onSync),
      const SizedBox(height: YmSpace.md),
      Text(l.t('billCancelHow'), style: TextStyle(fontSize: 12.5, color: context.muted, height: 1.4)),
    ]);
  }
}

/// Compact status line for the profile card / page forms.
class SubscriptionTile extends ConsumerWidget {
  final String kind;
  const SubscriptionTile({super.key, required this.kind});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    if (ref.watch(freeModeProvider).valueOrNull ?? true) {
      return const SizedBox.shrink();
    }
    final sub = ref.watch(subscriptionProvider(kind)).valueOrNull;
    if (sub == null) return const SizedBox.shrink();
    final until = sub.paidUntil;
    final (String title, String? sub2, YmTone tone) = !sub.live
        ? sub.status == 'on_hold'
            ? (l.t('billSt_on_hold'), l.t('billTileFix'), YmTone.danger)
            : (l.t('billTileStart'), l.t('billTileStartSub'), YmTone.accent)
        : sub.paymentIssue
            ? (l.t('billSt_grace'), l.t('billTileFix'), YmTone.warn)
            : sub.productId == null
                ? (l.t('billTileStart'), l.f('billLegacy', {'date': l.day(until!)}), YmTone.accent)
                : (
                    l.t(sub.trial ? 'billSt_trial' : 'billSt_${sub.status}'),
                    until == null ? null : l.f(sub.ending ? 'billEndsOn' : (sub.trial ? 'billFreeUntil' : 'billRenewsOn'), {'date': l.day(until)}),
                    sub.ending ? YmTone.warn : YmTone.success
                  );
    return YmCard(
      borderColor: ymToneColor(context, tone),
      onTap: () => openBilling(context, kind),
      children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              if (sub2 != null) Text(sub2, style: TextStyle(fontSize: 13, color: context.muted)),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: context.muted),
        ]),
      ],
    );
  }
}

// ═════════════════════════ Paid placement ═════════════════════════

/// One purchasable option in a promote sheet.
class _Offer extends StatelessWidget {
  final String title, subtitle;
  final String? price, badge;
  final bool busy;
  final VoidCallback? onTap;
  const _Offer({required this.title, required this.subtitle, required this.price, this.badge, this.busy = false, this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    return YmCard(
      borderColor: badge != null ? p.accent : null,
      borderWidth: badge != null ? 2 : 1,
      onTap: busy || price == null ? null : onTap,
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                if (badge != null) YmStatusPill(badge!, kind: YmPillKind.vip),
              ]),
              const SizedBox(height: 3),
              Text(subtitle, style: TextStyle(fontSize: 13, color: p.muted, height: 1.3)),
            ]),
          ),
          const SizedBox(width: 10),
          busy ? const YmSpinner() : Text(price ?? '—', style: ymDisplay(context, 20)),
        ]),
      ],
    );
  }
}

Future<void> showPromoteListing(BuildContext context, Listing e) => showYmSheet(context, PromoteListingSheet(listing: e));

/// Boost for 30 days (the main offer), plus VIP when configured in Play.
class PromoteListingSheet extends ConsumerStatefulWidget {
  final Listing listing;
  const PromoteListingSheet({super.key, required this.listing});
  @override
  ConsumerState<PromoteListingSheet> createState() => _PromoteListingState();
}

class _PromoteListingState extends ConsumerState<PromoteListingSheet> {
  String? buying;

  Future<void> _buy(String productId) async {
    final l = ref.read(l10nProvider);
    HapticFeedback.mediumImpact();
    setState(() => buying = productId);
    final r = await PlayBilling.instance.buy(productId, target: widget.listing.id);
    if (!mounted) return;
    setState(() => buying = null);
    refreshAfterPurchase(ref.invalidate, productId);
    if (!reportBuyResult(context, l, r)) return;
    HapticFeedback.heavyImpact();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).maybePop();
    messenger.showSnackBar(SnackBar(content: Text(l.t(productId == PlayIds.boost ? 'boostDone' : 'vipDone'))));
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final products = ref.watch(storeProductsProvider);
    final pr = products.valueOrNull ?? const <String, StoreProduct>{};
    final testing = ref.watch(freeModeProvider).valueOrNull ?? false;
    // Fresh copy: the boost / VIP may have just been extended.
    final e = ref.watch(listingsProvider).valueOrNull?.where((x) => x.id == widget.listing.id).firstOrNull ?? widget.listing;
    return YmSheetBody(children: [
      Text(l.t('promoteTitle'), style: context.text.headlineSmall),
      Text(e.title, style: TextStyle(fontSize: 13, color: context.muted)),
      if (testing) YmNotice(l.t('payTestMode'), tone: YmTone.info, icon: Icons.science_outlined),
      if (e.vip) YmNotice(l.f('vipActiveUntil', {'date': l.day(e.vipUntil!)}), tone: YmTone.success),
      if (e.boosted) YmNotice(l.f('boostActiveUntil', {'date': l.day(e.boostUntil!)}), tone: YmTone.info),
      if (!PlayBilling.enabled)
        YmNotice(l.t('payUnavailable'), tone: YmTone.neutral)
      else if (products.isLoading)
        const Center(child: Padding(padding: EdgeInsets.all(20), child: YmSpinner()))
      else if (pr[PlayIds.boost] == null && pr[PlayIds.vip7] == null && pr[PlayIds.vip30] == null)
        YmNotice(l.t('payNotConfigured'), tone: YmTone.warn)
      else ...[
        if (pr[PlayIds.boost] case final boost?)
          YmAppear(
            child: _BoostHero(
              price: boost.price,
              extend: e.boosted,
              busy: buying == PlayIds.boost,
              onTap: buying == null ? () => _buy(PlayIds.boost) : null,
            ),
          ),
        if (pr[PlayIds.vip7] case final vip?)
          YmAppear(
            index: 1,
            child: _Offer(
              title: l.t(e.vip ? 'vip7Extend' : 'vip7'),
              subtitle: l.t('vipSub'),
              price: vip.price,
              busy: buying == PlayIds.vip7,
              onTap: buying == null ? () => _buy(PlayIds.vip7) : null,
            ),
          ),
        if (pr[PlayIds.vip30] case final vip?)
          YmAppear(
            index: 2,
            child: _Offer(
              title: l.t(e.vip ? 'vip30Extend' : 'vip30'),
              subtitle: l.t('vip30Sub'),
              price: vip.price,
              badge: l.t('bestValue'),
              busy: buying == PlayIds.vip30,
              onTap: buying == null ? () => _buy(PlayIds.vip30) : null,
            ),
          ),
        Text(l.t('promoteFine'), style: TextStyle(fontSize: 12, color: context.muted, height: 1.35)),
      ],
      YmBtn(l.t('close'), kind: YmBtnKind.ghost, block: true, onTap: () => Navigator.of(context).maybePop()),
    ]);
  }
}

/// The boost offer: blue card, what you get, one big button.
class _BoostHero extends ConsumerWidget {
  final String price;
  final bool extend, busy;
  final VoidCallback? onTap;
  const _BoostHero({required this.price, required this.extend, required this.busy, this.onTap});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    const fg = Colors.white;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.blue, Color.lerp(p.blue, Colors.black, .35)!],
        ),
        boxShadow: [BoxShadow(color: p.blue.withValues(alpha: .35), blurRadius: 22, offset: const Offset(0, 10))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('⚡', style: TextStyle(fontSize: 22)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(l.t(extend ? 'boostExtendTitle' : 'boostTitle').toUpperCase(),
                style: const TextStyle(fontFamily: YmFonts.display, fontSize: 21, fontWeight: FontWeight.w700, color: fg, letterSpacing: .4)),
          ),
        ]),
        const SizedBox(height: 6),
        Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 6, children: [
          Text(price, style: ymDisplay(context, 40, color: fg)),
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(l.f('boostPer', {'n': '${PlayIds.boostDays}'}), style: TextStyle(color: fg.withValues(alpha: .85), fontWeight: FontWeight.w600)),
          ),
        ]),
        const SizedBox(height: 10),
        for (final k in const ['boostPoint1', 'boostPoint2', 'boostPoint3'])
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.check_rounded, size: 18, color: fg),
              const SizedBox(width: 8),
              Expanded(child: Text(l.t(k), style: TextStyle(color: fg.withValues(alpha: .95), fontSize: 13.5, height: 1.3))),
            ]),
          ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(YmRadii.md),
            child: InkWell(
              borderRadius: BorderRadius.circular(YmRadii.md),
              onTap: busy ? null : onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Center(
                  child: busy
                      ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: p.blue))
                      : Text(l.f(extend ? 'boostCtaExtend' : 'boostCta', {'price': price}),
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Color.lerp(p.blue, Colors.black, .2))),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// TOP placement card for my live mechanic / tow page.
class PageTopCard extends ConsumerStatefulWidget {
  final String pageId;
  final DateTime? topUntil;
  const PageTopCard({super.key, required this.pageId, required this.topUntil});
  @override
  ConsumerState<PageTopCard> createState() => _PageTopCardState();
}

class _PageTopCardState extends ConsumerState<PageTopCard> {
  bool busy = false;

  Future<void> _buy() async {
    final l = ref.read(l10nProvider);
    HapticFeedback.mediumImpact();
    setState(() => busy = true);
    final r = await PlayBilling.instance.buy(PlayIds.top7, target: widget.pageId);
    if (!mounted) return;
    setState(() => busy = false);
    refreshAfterPurchase(ref.invalidate, PlayIds.top7);
    if (reportBuyResult(context, l, r)) ymToast(context, l.t('topDone'));
  }

  @override
  Widget build(BuildContext context) {
    if (!PlayBilling.enabled || (ref.watch(freeModeProvider).valueOrNull ?? true)) {
      return const SizedBox.shrink();
    }
    final l = ref.watch(l10nProvider);
    final price = ref.watch(storeProductsProvider).valueOrNull?[PlayIds.top7]?.price;
    if (price == null) return const SizedBox.shrink();
    final until = widget.topUntil;
    final active = until != null && until.isAfter(DateTime.now());
    return _Offer(
      title: l.t(active ? 'topExtend' : 'topTitle'),
      subtitle: active ? l.f('topActiveUntil', {'date': l.day(until)}) : l.t('topSub'),
      price: price,
      badge: active ? 'TOP' : null,
      busy: busy,
      onTap: _buy,
    );
  }
}

/// Keeps Google Play purchases flowing to the server while the app runs
/// (interrupted purchases are finished on start) and refreshes what they change.
void startBilling(WidgetRef ref) {
  final b = PlayBilling.instance;
  b.onApplied = (id) => refreshAfterPurchase(ref.invalidate, id);
  b.start();
  unawaited(b.restore());
}
