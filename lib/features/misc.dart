import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/backend.dart';
import '../core/config.dart';
import '../core/play_billing.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

class TermsScreen extends ConsumerWidget {
  const TermsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    Widget block(String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: YmSpace.xl),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: context.text.titleLarge),
            const SizedBox(height: YmSpace.sm),
            Text(body, style: context.text.bodyLarge?.copyWith(color: context.muted)),
          ]),
        );
    return YmScaffold(
      title: l.t('terms'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.sm, YmSpace.page, YmSpace.xxl),
        children: [
          block(l.t('tosTitle'), l.t('tosBody')),
          block(l.t('contentTitle'), l.t('contentBody')),
          block(l.t('privacyTitle'), l.t('privacyBody')),
          Padding(
            padding: const EdgeInsets.only(bottom: YmSpace.xl),
            child: Align(
              alignment: Alignment.centerLeft,
              child: YmBtn(l.t('privacyFull'), kind: YmBtnKind.ghost, small: true, icon: Icons.open_in_new_rounded,
                  onTap: () => launchUrl(Uri.parse(AppConfig.privacyUrl), mode: LaunchMode.externalApplication)),
            ),
          ),
          // Store-specific wording: only where Google Play is the way to pay.
          if (PlayBilling.enabled) block(l.t('paymentsTitle'), l.t('paymentsBody')),
        ],
      ),
    );
  }
}

class NotifsScreen extends ConsumerWidget {
  const NotifsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final items = ref.watch(notifProvider);
    return YmScaffold(
      title: l.t('notifs'),
      actions: [
        if (items.isNotEmpty)
          TextButton(onPressed: () => ref.read(notifProvider.notifier).clear(), child: Text(l.t('clear'))),
      ],
      body: items.isEmpty
          ? Center(child: YmEmpty(l.t('noNotifs'), icon: Icons.notifications_none_rounded))
          : ListView(
              padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.sm, YmSpace.page, YmSpace.xl),
              children: [
                YmSection(children: [
                  for (final n in items)
                    YmRow(
                      title: n.title,
                      subtitle: n.body,
                      value: l.ago(n.at),
                      chevron: false,
                      onTap: n.route == null ? null : () => context.push(n.route!),
                    ),
                ]),
              ],
            ),
    );
  }
}

class NotFoundScreen extends ConsumerWidget {
  const NotFoundScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    return Scaffold(
      body: Center(
        child: YmEmpty(l.t('notFound'), icon: Icons.explore_off_outlined, actionLabel: l.t('toMap'), onAction: () => context.go('/map')),
      ),
    );
  }
}
