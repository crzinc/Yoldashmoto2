import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../features/admin.dart';
import '../features/billing.dart';
import '../features/chat.dart';
import '../features/auth.dart';
import '../features/directory_tow.dart';
import '../features/electro_garage.dart';
import '../features/fleet.dart';
import '../features/forum.dart';
import '../features/social.dart';
import 'social.dart';
import '../features/garage_history_profile.dart';
import '../features/home_map.dart';
import '../features/marketplace.dart';
import '../features/mechanic.dart';
import '../features/parts.dart';
import '../features/profile.dart';
import '../features/misc.dart';
import '../features/sos.dart';
import 'art.dart';
import 'models.dart';
import 'notify.dart';
import 'play_billing.dart';
import 'realtime.dart';
import 'store.dart';
import 'theme.dart';

/// Notifies GoRouter of session changes without rebuilding the router.
class SessionRefresh extends ValueNotifier<Session> {
  SessionRefresh(super.value);
}

const _publicRoutes = ['/welcome', '/login', '/signup', '/terms'];
const tabRoutes = ['/map', '/masters', '/tow', '/forum', '/market', '/profile'];

final rootNavKey = GlobalKey<NavigatorState>();

GoRouter buildRouter(SessionRefresh refresh) {
  return GoRouter(
    navigatorKey: rootNavKey,
    initialLocation: refresh.value.loggedIn ? '/map' : '/welcome',
    refreshListenable: refresh,
    redirect: (ctx, state) {
      final s = refresh.value;
      final loc = state.uri.path;
      if (!s.loggedIn && !_publicRoutes.contains(loc)) return '/welcome';
      // First Google / Apple sign-in: nickname and motorcycle come first.
      if (s.loggedIn && s.needsSetup && loc != '/setup' && loc != '/terms') return '/setup';
      if (s.loggedIn && !s.needsSetup && loc == '/setup') return '/map';
      if (s.loggedIn && ['/welcome', '/login', '/signup'].contains(loc)) return '/map';
      // Client-side convenience only — RLS is the real guard.
      if ((loc == '/admin' || loc.startsWith('/admin/')) && !s.isAdmin) return '/map';
      if ((loc == '/work' || loc == '/job') && s.role != UserRole.mechanic) return '/map';
      return null;
    },
    errorBuilder: (ctx, state) => const NotFoundScreen(),
    routes: [
      GoRoute(path: '/welcome', builder: (_, __) => const WelcomeScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/signup', builder: (_, __) => const SignupScreen()),
      GoRoute(path: '/setup', builder: (_, __) => const SetupScreen()),
      GoRoute(path: '/u/:id', builder: (_, st) => PublicProfileScreen(id: st.pathParameters['id']!)),
      GoRoute(path: '/terms', builder: (_, __) => const TermsScreen()),
      StatefulShellRoute.indexedStack(
        builder: (ctx, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/map', builder: (_, __) => const MapScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/masters', builder: (_, __) => const MastersScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/tow', builder: (_, __) => const TowScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/forum', builder: (_, __) => const ForumScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/market', builder: (_, st) => MarketScreen(shop: st.uri.queryParameters['shop'] == '1'))]),
          StatefulShellBranch(routes: [GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen())]),
        ],
      ),
      GoRoute(path: '/sos/new', builder: (_, __) => const SosFormScreen()),
      GoRoute(path: '/sos/track', builder: (_, __) => const SosTrackScreen()),
      GoRoute(path: '/sos/view/:id', builder: (_, st) => SosViewScreen(id: st.pathParameters['id']!)),
      GoRoute(path: '/crash', builder: (_, st) => CrashScreen(test: st.uri.queryParameters['test'] == '1')),
      GoRoute(path: '/call/new', builder: (_, __) => const CallMechanicScreen()),
      GoRoute(path: '/call/track', builder: (_, __) => const OrderTrackScreen()),
      GoRoute(path: '/work', builder: (_, __) => const WorkScreen()),
      GoRoute(path: '/job', builder: (_, __) => const JobScreen()),
      GoRoute(path: '/mechanic/edit', builder: (_, __) => const MechanicEditScreen()),
      GoRoute(path: '/tow/edit', builder: (_, __) => const TowEditScreen()),
      GoRoute(path: '/tow-list', builder: (_, __) => const TowListScreen()),
      GoRoute(path: '/garage', builder: (_, __) => const GarageScreen()),
      GoRoute(path: '/friends', builder: (_, __) => const FriendsScreen()),
      GoRoute(path: '/ride', builder: (_, __) => const RideScreen()),
      GoRoute(path: '/activity', builder: (_, __) => const ActivityScreen()),
      GoRoute(path: '/notifs', builder: (_, __) => const NotifsScreen()),
      GoRoute(path: '/contacts', builder: (_, __) => const ContactsScreen()),
      GoRoute(path: '/eg/:id', builder: (_, st) => EgModelScreen(id: st.pathParameters['id']!)),
      GoRoute(path: '/fleet', builder: (_, __) => const FleetScreen()),
      GoRoute(path: '/my-parts', builder: (_, __) => const MyPartsScreen()),
      GoRoute(path: '/part/:id', builder: (_, st) => PartScreen(id: st.pathParameters['id']!)),
      GoRoute(path: '/my-listings', builder: (_, __) => const MyListingsScreen()),
      GoRoute(path: '/listing/new', builder: (_, __) => const ListingEditScreen()),
      GoRoute(path: '/listing/:id/edit', builder: (_, st) => ListingEditScreen(id: st.pathParameters['id'])),
      GoRoute(path: '/listing/:id', builder: (_, st) => ListingDetailScreen(id: st.pathParameters['id']!)),
      GoRoute(path: '/forum/:id', builder: (_, st) => ForumPostScreen(id: st.pathParameters['id']!)),
      GoRoute(path: '/admin', builder: (_, __) => const AdminScreen()),
      GoRoute(path: '/chats', builder: (_, __) => const ChatsScreen()),
      GoRoute(path: '/blocked', builder: (_, __) => const BlockedUsersScreen()),
      GoRoute(
          path: '/chat/:id',
          builder: (ctx, st) => Consumer(
              builder: (_, ref, __) => ChatScreen(
                  id: st.pathParameters['id']!,
                  title: st.uri.queryParameters['t'] ?? ref.read(l10nProvider).t('chat')))),
      GoRoute(
          path: '/billing/:kind',
          redirect: (_, st) => const ['mechanic', 'tow'].contains(st.pathParameters['kind']) ? null : '/map',
          builder: (_, st) => SubscriptionScreen(kind: st.pathParameters['kind']!)),
      GoRoute(path: '/mechanic/:id', builder: (_, st) => MechanicDetailScreen(id: st.pathParameters['id']!)),
      GoRoute(path: '/tow/:id', builder: (_, st) => TowDetailScreen(id: st.pathParameters['id']!)),
    ],
  );
}

/// Bottom tab bar (demo `nav.tabs`): 6 tabs, line icons, sliding amber
/// indicator, red badge with nearby SOS count on the map tab.
class AppShell extends ConsumerStatefulWidget {
  final StatefulNavigationShell shell;
  const AppShell({super.key, required this.shell});
  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() => ref.read(liveSyncProvider).start());
    // Friends, group ride and live link: who sees my position.
    Future.microtask(() => ref.read(socialProvider.notifier).start());
    // Oil change, insurance, inspection: at most one reminder a day.
    Future.delayed(const Duration(seconds: 5), () => mounted ? checkBikeReminders(ref) : null);
    // Google Play: finish purchases interrupted earlier, listen for new ones.
    Future.microtask(() => startBilling(ref));
    notifRoute.addListener(_onNotifRoute);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onNotifRoute());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    notifRoute.removeListener(_onNotifRoute);
    PlayBilling.instance.onApplied = null; // holds this shell's ref
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(liveSyncProvider).ensureLocation();
      ref.read(liveSyncProvider).refreshAll();
      unawaited(ref.read(socialProvider.notifier).refresh());
    }
  }

  void _onNotifRoute() {
    final r = notifRoute.value;
    if (r == null || !mounted) return;
    notifRoute.value = null;
    tabRoutes.contains(r) ? context.go(r) : context.push(r);
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final sosCount = ref.watch(sosFeedProvider).length;
    ref.listen<bool>(crashAlertProvider, (prev, next) {
      if (next) {
        ref.read(crashAlertProvider.notifier).state = false;
        context.push('/crash');
      }
    });
    const tabs = [
      ('map', 'tab_map'),
      ('wrench', 'tab_masters'),
      ('truck', 'tab_tow'),
      ('forum', 'tab_forum'),
      ('tag', 'tab_market'),
      ('user', 'tab_me'),
    ];
    final cur = widget.shell.currentIndex;
    final p = context.ym;
    return Scaffold(
      body: widget.shell,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(color: p.surface, border: Border(top: BorderSide(color: p.line))),
        child: SafeArea(
          top: false,
          child: Row(children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(
                child: Semantics(
                  selected: cur == i,
                  button: true,
                  label: l.t(tabs[i].$2),
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.shell.goBranch(i, initialLocation: i == cur);
                    },
                    child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
                      AnimatedScale(
                        scale: cur == i ? 1 : 0,
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutBack,
                        child: FractionallySizedBox(
                          widthFactor: .5,
                          child: Container(
                            height: 3,
                            decoration: BoxDecoration(
                                color: p.accent, borderRadius: const BorderRadius.vertical(bottom: Radius.circular(3))),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(1, 9, 1, 10),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          AnimatedScale(
                            scale: cur == i ? 1.1 : 1,
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOut,
                            child: YmGlyph(tabs[i].$1, size: 23, color: cur == i ? p.ink : p.muted),
                          ),
                          const SizedBox(height: 3),
                          AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 200),
                            style: TextStyle(
                                fontFamily: YmFonts.body,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: .2,
                                color: cur == i ? p.ink : p.muted),
                            child: Text(l.t(tabs[i].$2), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ]),
                      ),
                      if (i == 0 && sosCount > 0)
                        Positioned(
                          top: 5,
                          left: 0,
                          right: 0,
                          child: Align(
                            alignment: const Alignment(.35, 0),
                            child: Container(
                              constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(color: p.sos, borderRadius: BorderRadius.circular(9)),
                              child: Text('$sosCount',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: p.onSos, fontSize: 10.5, fontWeight: FontWeight.w700)),
                            ),
                          ),
                        ),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
