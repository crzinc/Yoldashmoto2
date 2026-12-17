import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/backend.dart';
import '../core/models.dart';
import '../core/pickers.dart';
import '../core/repo.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'chat.dart' show confirmBlockUser;
import 'directory_tow.dart' show showMasterSheet;

/// Forum (demo "forum.html"): riders post a problem, mechanics and riders
/// answer, ▲▼ votes, the author marks the best answer.
const forumCats = ['repair', 'parts', 'route', 'question', 'other'];

typedef ForumFilter = ({String? cat, String sort, String q});

final forumFilterProvider = StateProvider<ForumFilter>((_) => (cat: null, sort: 'new', q: ''));

final forumFeedProvider = FutureProvider.autoDispose<List<ForumPost>>((ref) {
  final f = ref.watch(forumFilterProvider);
  ref.watch(sessionProvider.select((s) => s.loggedIn));
  return Repo.forumFeed(cat: f.cat, q: f.q, sort: f.sort);
});

final myForumPostsProvider = FutureProvider.autoDispose<List<ForumPost>>((ref) {
  ref.watch(sessionProvider.select((s) => s.loggedIn));
  return Repo.forumFeed(mine: true);
});

/// Votes cast in this session, shown at once (target id → (score, my vote)).
final _votes = StateProvider<Map<String, (int, int)>>((_) => const {});

bool _mine(String? authorId) => authorId != null && authorId == Repo.forumMe;

void openForumPost(BuildContext context, String id) => context.push('/forum/$id');

void _refreshForum(WidgetRef ref) {
  ref.invalidate(forumFeedProvider);
  ref.invalidate(myForumPostsProvider);
}

/// ▲ / ▼ with an optimistic score; the server's total wins when it answers.
Future<void> _vote(BuildContext context, WidgetRef ref, String id, String kind, int score, int my, int tap) async {
  HapticFeedback.selectionClick();
  final next = my == tap ? 0 : tap;
  final local = score - my + next;
  final map = ref.read(_votes.notifier);
  map.state = {...map.state, id: (local, next)};
  final total = await Repo.forumVote(id, kind, next);
  if (total != null) {
    map.state = {...map.state, id: (total, next)};
  } else if (hasSupabase) {
    map.state = {...map.state, id: (score, my)};
    if (context.mounted) ymToast(context, ref.read(l10nProvider).t('errNetwork'));
  }
}

// ═════════════════════════ Feed (tab) ═════════════════════════

class ForumScreen extends ConsumerStatefulWidget {
  const ForumScreen({super.key});
  @override
  ConsumerState<ForumScreen> createState() => _ForumScreenState();
}

class _ForumScreenState extends ConsumerState<ForumScreen> {
  late final q = TextEditingController(text: ref.read(forumFilterProvider).q);
  Timer? _debounce;

  /// Only questions nobody has answered yet (so mechanics can help).
  bool unanswered = false;

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    super.dispose();
  }

  void _search(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 320), () {
      final f = ref.read(forumFilterProvider);
      ref.read(forumFilterProvider.notifier).state = (cat: f.cat, sort: f.sort, q: v.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final f = ref.watch(forumFilterProvider);
    final async = ref.watch(forumFeedProvider);
    final list = [for (final x in async.valueOrNull ?? const <ForumPost>[]) if (!unanswered || x.replies == 0) x];
    void set({String? cat, bool clearCat = false, String? sort}) => ref.read(forumFilterProvider.notifier).state =
        (cat: clearCat ? null : (cat ?? f.cat), sort: sort ?? f.sort, q: f.q);

    return YmPage(
      title: l.t('forumTitle'),
      subtitle: l.t('forumSub'),
      actions: [YmBtn(l.t('forumNew'), small: true, kind: YmBtnKind.accent, onTap: () => showForumPostForm(context))],
      onRefresh: () async {
        ref.read(_votes.notifier).state = const {};
        _refreshForum(ref);
      },
      header: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: YmSpace.page),
          child: TextField(
            controller: q,
            onChanged: _search,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 15),
            decoration: InputDecoration(
              hintText: l.t('forumSearch'),
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: f.q.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        q.clear();
                        _search('');
                      },
                    ),
            ),
          ),
        ),
      ]),
      children: [
        GridView.count(
          crossAxisCount: 3,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.45,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            for (final c in forumCats)
              YmBigTile(
                square: true,
                icon: _catIcon(c),
                label: l.t('fcat_$c'),
                selected: f.cat == c && !unanswered,
                onTap: () {
                  setState(() => unanswered = false);
                  set(cat: f.cat == c ? null : c, clearCat: f.cat == c);
                },
              ),
            YmBigTile(
              square: true,
              icon: Icons.help_outline_rounded,
              label: l.t('unansweredLbl'),
              selected: unanswered,
              onTap: () {
                setState(() => unanswered = !unanswered);
                set(clearCat: true);
              },
            ),
          ],
        ),
        Row(children: [
          for (final s in ['new', 'top']) ...[
            if (s == 'top') const SizedBox(width: 6),
            YmChip(label: l.t('fsort_$s'), selected: f.sort == s, onTap: () => set(sort: s)),
          ],
        ]),
        if (async.isLoading && !async.hasValue)
          for (var i = 0; i < 4; i++) const YmSkeleton(height: 132)
        else if (async.hasError && !async.hasValue)
          YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: () => ref.invalidate(forumFeedProvider))
        else if (list.isEmpty)
          f.q.isEmpty && f.cat == null && !unanswered
              ? YmEmpty(l.t('forumEmpty'), subtitle: l.t('forumEmptySub'), icon: Icons.forum_outlined, actionLabel: l.t('forumNew'), onAction: () => showForumPostForm(context))
              : YmEmptyBox(l.t('nothingFound'))
        else
          for (final (i, p) in list.indexed) YmAppear(key: ValueKey(p.id), index: i, child: ForumPostCard(post: p)),
      ],
    );
  }
}

IconData _catIcon(String c) => switch (c) {
      'repair' => Icons.build_rounded,
      'parts' => Icons.inventory_2_rounded,
      'route' => Icons.route_rounded,
      'question' => Icons.quiz_rounded,
      _ => Icons.more_horiz_rounded,
    };

class ForumPostCard extends ConsumerWidget {
  final ForumPost post;
  const ForumPostCard({super.key, required this.post});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final x = post;
    final (score, my) = ref.watch(_votes)[x.id] ?? (x.votes, x.myVote);
    return YmCard(
      borderColor: x.solved ? p.ok.withValues(alpha: .55) : null,
      onTap: () => openForumPost(context, x.id),
      children: [
        Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          YmTag(l.t('fcat_${x.cat}')),
          if (x.solved) YmStatusPill(l.t('forumSolved'), kind: YmPillKind.free),
          if (_mine(x.authorId)) YmStatusPill(l.t('yours')),
          Text('${x.authorName ?? '—'} · ${l.ago(x.at)}', style: TextStyle(fontSize: 12.5, color: p.muted)),
        ]),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(x.title, style: context.text.titleLarge),
              if (x.body.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(x.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: p.muted, height: 1.35)),
              ],
            ]),
          ),
          if (x.photos.isNotEmpty) ...[
            const SizedBox(width: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(x.photos.first, width: 58, height: 58, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
            ),
          ],
        ]),
        Row(children: [
          VoteBox(score: score, my: my, onVote: (v) => _vote(context, ref, x.id, 'post', score, my, v)),
          const SizedBox(width: 12),
          Icon(Icons.chat_bubble_outline_rounded, size: 16, color: p.muted),
          const SizedBox(width: 4),
          Text(l.n('answersN', x.replies), style: TextStyle(fontSize: 13, color: p.muted)),
          if (x.ustaReplied) ...[
            const SizedBox(width: 12),
            Flexible(
              child: Text(l.t('ustaAnswered'),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.ink, fontWeight: FontWeight.w600)),
            ),
          ],
        ]),
      ],
    );
  }
}

/// Demo `.vote`: ▲ score ▼ pill; my vote in amber.
class VoteBox extends StatelessWidget {
  final int score, my;
  final ValueChanged<int> onVote;
  const VoteBox({super.key, required this.score, required this.my, required this.onVote});
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    Widget arrow(int v, IconData icon) => InkResponse(
          onTap: () => onVote(v),
          radius: 18,
          child: SizedBox(
            width: 30,
            height: 28,
            child: AnimatedScale(
              scale: my == v ? 1.18 : 1,
              duration: const Duration(milliseconds: 260),
              curve: Curves.elasticOut,
              child: Icon(icon, size: 22, color: my == v ? p.accent : p.muted),
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(999), border: Border.all(color: my != 0 ? p.accent : p.line)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        arrow(1, Icons.arrow_drop_up_rounded),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 20),
          child: Center(
            child: YmCount(score,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: my != 0 ? p.accent : p.ink, fontFeatures: const [FontFeature.tabularFigures()])),
          ),
        ),
        arrow(-1, Icons.arrow_drop_down_rounded),
      ]),
    );
  }
}

/// "🔧 Usta" — the author has an approved mechanic page; tap opens it.
class UstaBadge extends ConsumerWidget {
  final String page;
  const UstaBadge({super.key, required this.page});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    return GestureDetector(
      onTap: () async {
        final m = ref.read(mechanicsProvider).valueOrNull?.where((e) => e.id == page).firstOrNull ??
            await Repo.mechanicById(page, hereOf(ref));
        if (m != null && context.mounted) showMasterSheet(context, m);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: p.ink, borderRadius: BorderRadius.circular(999)),
        child: Text(l.t('ustaBadge'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: p.surface)),
      ),
    );
  }
}

// ═════════════════════════ Thread ═════════════════════════

class ForumPostScreen extends ConsumerStatefulWidget {
  final String id;
  const ForumPostScreen({super.key, required this.id});
  @override
  ConsumerState<ForumPostScreen> createState() => _ForumPostState();
}

class _ForumPostState extends ConsumerState<ForumPostScreen> {
  ForumPost? post;
  List<ForumReply> replies = const [];
  bool loading = true, failed = false, sending = false;
  ForumReply? replyTo;
  final text = TextEditingController();
  final focus = FocusNode();
  final scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    // Instant first paint from the feed; the server copy follows.
    post = ref.read(forumFeedProvider).valueOrNull?.where((p) => p.id == widget.id).firstOrNull;
    _load();
  }

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([Repo.forumPost(widget.id), Repo.forumThread(widget.id)]);
      if (!mounted) return;
      // Fresh rows carry my votes: drop the optimistic copies of this thread.
      final ids = {widget.id, for (final x in r[1] as List<ForumReply>) x.id};
      final v = ref.read(_votes.notifier);
      v.state = {for (final e in v.state.entries) if (!ids.contains(e.key)) e.key: e.value};
      setState(() {
        post = r[0] as ForumPost?;
        replies = r[1] as List<ForumReply>;
        loading = false;
        failed = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          failed = post == null;
        });
      }
    }
  }

  Future<void> _send() async {
    final l = ref.read(l10nProvider);
    final t = text.text.trim();
    if (t.isEmpty) return ymToast(context, l.t('replyEmpty'));
    setState(() => sending = true);
    final err = await Repo.addForumReply(widget.id, t, parent: replyTo?.parent ?? replyTo?.id);
    if (!mounted) return;
    setState(() => sending = false);
    if (err != null) return ymToast(context, l.t(err));
    HapticFeedback.mediumImpact();
    text.clear();
    setState(() => replyTo = null);
    focus.unfocus();
    await _load();
    _refreshForum(ref);
    if (!mounted) return;
    ymToast(context, l.t('replySent'));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) scroll.animateTo(scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
    });
  }

  Future<void> _markBest(ForumReply r) async {
    final l = ref.read(l10nProvider);
    final ok = await Repo.markBestReply(widget.id, r.id);
    if (!mounted) return;
    if (!ok) return ymToast(context, l.t('errNetwork'));
    HapticFeedback.heavyImpact();
    setState(() => post = post?.copyWith(bestReply: r.id));
    _refreshForum(ref);
    ymToast(context, l.t('bestMarked'));
  }

  Future<void> _deleteReply(ForumReply r) async {
    final l = ref.read(l10nProvider);
    final yes = await ymConfirm(context, title: l.t('deleteReplyQ'), confirm: l.t('delete'), cancel: l.t('cancel'), destructive: true);
    if (!yes) return;
    final ok = await Repo.deleteForumReply(widget.id, r.id);
    if (!mounted) return;
    if (!ok) return ymToast(context, l.t('errNetwork'));
    await _load();
    _refreshForum(ref);
  }

  Future<void> _deletePost() async {
    final l = ref.read(l10nProvider);
    final yes = await ymConfirm(context, title: l.t('deletePostQ'), body: l.t('deletePostBody'), confirm: l.t('delete'), cancel: l.t('cancel'), destructive: true);
    if (!yes) return;
    final ok = await Repo.deleteForumPost(widget.id);
    if (!mounted) return;
    if (!ok) return ymToast(context, l.t('errNetwork'));
    _refreshForum(ref);
    final messenger = ScaffoldMessenger.of(context);
    context.canPop() ? context.pop() : context.go('/forum');
    messenger.showSnackBar(SnackBar(content: Text(l.t('postDeleted'))));
  }

  Future<void> _report(String kind, String id) async {
    final l = ref.read(l10nProvider);
    final r = await ymPrompt(context, title: l.t('reportForum'), hint: l.t('reportHint'), confirm: l.t('send'), cancel: l.t('cancel'));
    if (r == null) return;
    final ok = await Backend.report(kind, id, r);
    if (mounted) ymToast(context, l.t(ok ? 'reportSent' : 'errNetwork'));
  }

  /// Blocks an author; blocking the post's author leaves the post.
  Future<void> _block(String userId, String? name, {bool postAuthor = false}) async {
    if (!await confirmBlockUser(context, ref, userId, name: name) || !mounted) return;
    _refreshForum(ref);
    if (postAuthor) {
      context.canPop() ? context.pop() : context.go('/forum');
    } else {
      await _load();
    }
  }

  void _replyTo(ForumReply r) {
    setState(() => replyTo = r);
    focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final x = post;
    final mineP = _mine(x?.authorId);
    final admin = ref.watch(sessionProvider).isAdmin;
    final usta = ref.watch(sessionProvider).role == UserRole.mechanic;

    final Widget body;
    if (x == null) {
      body = loading
          ? const Center(child: YmSpinner())
          : YmEmpty(l.t(failed ? 'errLoad' : 'postGone'), icon: failed ? Icons.cloud_off_rounded : Icons.forum_outlined,
              actionLabel: failed ? l.t('retry') : null, onAction: failed ? _load : null);
    } else {
      final (score, my) = ref.watch(_votes)[x.id] ?? (x.votes, x.myVote);
      final tops = replies.where((r) => r.parent == null).toList()
        ..sort((a, b) {
          if (a.id == x.bestReply) return -1;
          if (b.id == x.bestReply) return 1;
          final va = ref.read(_votes)[a.id]?.$1 ?? a.votes, vb = ref.read(_votes)[b.id]?.$1 ?? b.votes;
          return vb != va ? vb.compareTo(va) : a.at.compareTo(b.at);
        });
      var i = 0;
      body = RefreshIndicator(
        onRefresh: _load,
        color: p.accent,
        child: ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.sm, YmSpace.page, YmSpace.xl), children: [
          Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            YmTag(l.t('fcat_${x.cat}')),
            if (x.solved) YmStatusPill(l.t('forumSolved'), kind: YmPillKind.free),
            Text([x.authorName ?? '—', x.bike, l.ago(x.at)].whereType<String>().where((e) => e.isNotEmpty).join(' · '),
                style: TextStyle(fontSize: 12.5, color: p.muted)),
            if (x.ustaPage != null) UstaBadge(page: x.ustaPage!),
          ]),
          const SizedBox(height: 10),
          Text(x.title, style: context.text.headlineSmall),
          if (x.body.isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText(x.body, style: context.text.bodyLarge),
          ],
          if (x.photos.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 120,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final (k, u) in x.photos.indexed)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => showPhotoViewer(context, x.photos, initial: k),
                      child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(u, width: 120, height: 120, fit: BoxFit.cover)),
                    ),
                  ),
              ]),
            ),
          ],
          const SizedBox(height: 12),
          Row(children: [
            VoteBox(score: score, my: my, onVote: (v) => _vote(context, ref, x.id, 'post', score, my, v)),
            const Spacer(),
            if (mineP || admin) ...[
              if (mineP)
                TextButton.icon(
                  onPressed: () => showForumPostForm(context, edit: x).then((_) => _load()),
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: Text(l.t('edit')),
                ),
              TextButton(onPressed: _deletePost, child: Text(l.t('delete'), style: TextStyle(color: p.sos))),
            ] else ...[
              TextButton.icon(
                onPressed: () => _report('forum_post', x.id),
                icon: Icon(Icons.flag_outlined, size: 17, color: p.muted),
                label: Text(l.t('report'), style: TextStyle(color: p.muted)),
              ),
              if (x.authorId != null)
                TextButton.icon(
                  onPressed: () => _block(x.authorId!, x.authorName, postAuthor: true),
                  icon: Icon(Icons.block_rounded, size: 17, color: p.muted),
                  label: Text(l.t('block'), style: TextStyle(color: p.muted)),
                ),
            ],
          ]),
          const SizedBox(height: 6),
          YmLbl(l.f('answersTitle', {'n': '${replies.length}'})),
          const SizedBox(height: 10),
          if (loading && replies.isEmpty)
            const YmSkeleton(height: 90)
          else if (replies.isEmpty)
            YmEmptyBox(l.t('noAnswersYet'))
          else
            for (final r in tops) ...[
              YmAppear(
                key: ValueKey(r.id),
                index: i++,
                child: _ReplyTile(
                  r: r,
                  best: x.bestReply == r.id,
                  canMarkBest: mineP && !_mine(r.authorId) && x.bestReply != r.id,
                  onReply: () => _replyTo(r),
                  onBest: () => _markBest(r),
                  onDelete: () => _deleteReply(r),
                  onReport: () => _report('forum_reply', '${widget.id}/${r.id}'),
                  onBlock: r.authorId == null ? null : () => _block(r.authorId!, r.authorName),
                ),
              ),
              for (final c in replies.where((c) => c.parent == r.id))
                YmAppear(
                  key: ValueKey(c.id),
                  index: i++,
                  child: _ReplyTile(
                    r: c,
                    child: true,
                    onReply: () => _replyTo(c),
                    onDelete: () => _deleteReply(c),
                    onReport: () => _report('forum_reply', '${widget.id}/${c.id}'),
                    onBlock: c.authorId == null ? null : () => _block(c.authorId!, c.authorName),
                  ),
                ),
            ],
        ]),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.up(l.t('forumTitle')))),
      body: SafeArea(bottom: false, child: body),
      bottomNavigationBar: x == null
          ? null
          : _Composer(
              ctrl: text,
              focus: focus,
              sending: sending,
              hint: l.t(usta ? 'replyHintUsta' : 'replyHint'),
              replyTo: replyTo?.authorName,
              onCancelReply: () => setState(() => replyTo = null),
              onSend: _send,
            ),
    );
  }
}

class _ReplyTile extends ConsumerWidget {
  final ForumReply r;
  final bool best, child, canMarkBest;
  final VoidCallback onReply, onDelete, onReport;
  final VoidCallback? onBest, onBlock;
  const _ReplyTile({
    required this.r,
    this.best = false,
    this.child = false,
    this.canMarkBest = false,
    required this.onReply,
    this.onBest,
    required this.onDelete,
    required this.onReport,
    this.onBlock,
  });
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final (score, my) = ref.watch(_votes)[r.id] ?? (r.votes, r.myVote);
    final mine = _mine(r.authorId);
    final admin = ref.watch(sessionProvider).isAdmin;
    final tile = AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        decoration: BoxDecoration(
          color: best ? Color.alphaBlend(p.ok.withValues(alpha: .08), p.soft) : p.soft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: best ? p.ok : p.line, width: best ? 2 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (best) ...[
            YmStatusPill(l.t('bestAnswer'), kind: YmPillKind.free),
            const SizedBox(height: 6),
          ],
          Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(r.authorName ?? '—', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            if (r.ustaPage != null) UstaBadge(page: r.ustaPage!),
            if (mine) YmStatusPill(l.t('yours')),
            Text(l.ago(r.at), style: TextStyle(fontSize: 12.5, color: p.muted)),
          ]),
          const SizedBox(height: 5),
          Text(r.text, style: const TextStyle(fontSize: 14.5, height: 1.4)),
          const SizedBox(height: 4),
          Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            VoteBox(score: score, my: my, onVote: (v) => _vote(context, ref, r.id, 'reply', score, my, v)),
            _Link(l.t('replyBtn'), onReply),
            if (canMarkBest && onBest != null) _Link(l.t('markBest'), onBest!, color: p.ok),
            if (mine || admin) _Link(l.t('delete'), onDelete, color: p.sos) else _Link(l.t('report'), onReport),
            if (!mine && onBlock != null) _Link(l.t('block'), onBlock!),
          ]),
        ]),
    );
    if (!child) return Padding(padding: const EdgeInsets.only(bottom: 8), child: tile);
    // Answer to an answer: indented, with a thread line on the left.
    return Padding(
      padding: const EdgeInsets.only(left: 12, bottom: 8),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(width: 3, decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 8),
          Expanded(child: tile),
        ]),
      ),
    );
  }
}

class _Link extends StatelessWidget {
  final String text;
  final VoidCallback onTap;
  final Color? color;
  const _Link(this.text, this.onTap, {this.color});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color ?? context.muted)),
        ),
      );
}

/// Sticky answer box (demo: input + "Göndər"), "replying to …" line above.
class _Composer extends StatelessWidget {
  final TextEditingController ctrl;
  final FocusNode focus;
  final bool sending;
  final String hint;
  final String? replyTo;
  final VoidCallback onCancelReply, onSend;
  const _Composer({
    required this.ctrl,
    required this.focus,
    required this.sending,
    required this.hint,
    required this.replyTo,
    required this.onCancelReply,
    required this.onSend,
  });
  @override
  Widget build(BuildContext context) {
    final p = context.ym;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(color: p.surface, border: Border(top: BorderSide(color: p.line))),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(YmSpace.page, 8, YmSpace.page, 10),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                child: replyTo == null
                    ? const SizedBox(width: double.infinity)
                    : Consumer(
                        builder: (_, ref, __) {
                          final l = ref.watch(l10nProvider);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(children: [
                              Icon(Icons.subdirectory_arrow_right_rounded, size: 16, color: p.muted),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(l.f('replyingTo', {'name': replyTo!}),
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: p.muted)),
                              ),
                              GestureDetector(
                                onTap: onCancelReply,
                                child: Text(l.t('cancelReply'), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.ink)),
                              ),
                            ]),
                          );
                        },
                      ),
              ),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: TextField(
                    controller: ctrl,
                    focusNode: focus,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 400,
                    textCapitalization: TextCapitalization.sentences,
                    style: const TextStyle(fontSize: 15),
                    decoration: InputDecoration(hintText: hint, counterText: ''),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 46,
                  height: 46,
                  child: Material(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(YmRadii.md),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(YmRadii.md),
                      onTap: sending ? null : onSend,
                      child: Center(
                        child: sending ? YmSpinner(color: p.onAccent, size: 18) : Icon(Icons.send_rounded, color: p.onAccent, size: 20),
                      ),
                    ),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════ New / edit post ═════════════════════════

Future<void> showForumPostForm(BuildContext context, {ForumPost? edit}) => showYmSheet(context, ForumPostForm(edit: edit));

class ForumPostForm extends ConsumerStatefulWidget {
  final ForumPost? edit;
  const ForumPostForm({super.key, this.edit});
  @override
  ConsumerState<ForumPostForm> createState() => _ForumPostFormState();
}

class _ForumPostFormState extends ConsumerState<ForumPostForm> {
  late String? cat = widget.edit?.cat;
  late final title = TextEditingController(text: widget.edit?.title ?? '');
  late final body = TextEditingController(text: widget.edit?.body ?? '');
  late final bike = TextEditingController(
      text: widget.edit?.bike ?? (ref.read(bikesProvider).valueOrNull?.firstOrNull?.title ?? ''));
  late List<String> photos = [...?widget.edit?.photos];
  bool saving = false;

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    bike.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = ref.read(l10nProvider);
    if (cat == null) return ymToast(context, l.t('pickCategory'));
    if (title.text.trim().length < 5) return ymToast(context, l.t('titleTooShort'));
    setState(() => saving = true);
    final err = await Repo.saveForumPost(
      id: widget.edit?.id,
      cat: cat!,
      title: title.text,
      body: body.text,
      bike: bike.text,
      photos: photos,
    );
    if (!mounted) return;
    setState(() => saving = false);
    if (err != null) return ymToast(context, l.t(err));
    HapticFeedback.heavyImpact();
    if (widget.edit == null) ref.read(forumFilterProvider.notifier).state = (cat: null, sort: 'new', q: '');
    _refreshForum(ref);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).maybePop();
    messenger.showSnackBar(SnackBar(content: Text(l.t(widget.edit == null ? 'postSent' : 'postUpdated'))));
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    return YmSheetBody(children: [
      Text(l.t(widget.edit == null ? 'newPost' : 'editPost'), style: context.text.headlineSmall),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        YmLbl(l.t('categoryLbl')),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in forumCats) YmChip(label: l.t('fcat_$c'), selected: cat == c, onTap: () => setState(() => cat = c)),
        ]),
      ]),
      YmField(label: l.t('postTitleLbl'), hint: l.t('postTitleHint'), ctrl: title, maxLength: 90),
      YmField(label: l.t('postBodyLbl'), hint: l.t('postBodyHint'), ctrl: body, maxLines: 6, minLines: 3, maxLength: 1000),
      YmField(label: l.t('postBikeLbl'), hint: 'Yamaha MT-07', ctrl: bike, maxLength: 40),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        YmLbl(l.t('postPhotosLbl')),
        const SizedBox(height: 6),
        YmPhotoStrip(bucket: 'forum', photos: photos, max: 3, onChanged: (v) => setState(() => photos = v)),
      ]),
      YmBtn(l.t(widget.edit == null ? 'publish' : 'save'), kind: YmBtnKind.accent, block: true, busy: saving, onTap: saving ? null : _save),
      YmBtn(l.t('cancel'), kind: YmBtnKind.ghost, block: true, onTap: () => Navigator.of(context).maybePop()),
    ]);
  }
}

// ═════════════════════════ My posts (profile) ═════════════════════════

class MyForumPostsCard extends ConsumerWidget {
  const MyForumPostsCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final mine = ref.watch(myForumPostsProvider).valueOrNull ?? const <ForumPost>[];
    return YmCard(children: [
      Row(children: [
        Expanded(child: Text(l.f('myPostsN', {'n': '${mine.length}'}), style: context.text.titleMedium)),
        YmBtn(l.t('forumNew'), small: true, kind: YmBtnKind.accent, onTap: () => showForumPostForm(context)),
      ]),
      if (mine.isEmpty)
        Text(l.t('noMyPosts'), style: TextStyle(fontSize: 13, color: p.muted))
      else
        for (final x in mine.take(5))
          Container(
            padding: const EdgeInsets.only(top: 10),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
            child: Row(children: [
              Expanded(
                child: InkWell(
                  onTap: () => openForumPost(context, x.id),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(x.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                      [l.t('fcat_${x.cat}'), '💬 ${x.replies}', '▲ ${x.votes}', if (x.solved) '✅'].join(' · '),
                      style: TextStyle(fontSize: 12.5, color: p.muted),
                    ),
                  ]),
                ),
              ),
              IconButton(
                tooltip: l.t('edit'),
                icon: const Icon(Icons.edit_outlined, size: 19),
                onPressed: () => showForumPostForm(context, edit: x),
              ),
            ]),
          ),
    ]);
  }
}
