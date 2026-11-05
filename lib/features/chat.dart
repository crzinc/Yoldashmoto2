import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/backend.dart';
import '../core/models.dart';
import '../core/repo.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

/// Opens (finds or creates) a chat and shows it. [kind]: sos | order |
/// listing | support; the server checks that the two people are linked.
Future<void> openChat(BuildContext context, WidgetRef ref, String kind,
    {String? refId, String? other, required String title}) async {
  final l = ref.read(l10nProvider);
  final id = await Repo.openChat(kind, ref: refId, other: other);
  if (!context.mounted) return;
  if (id == null) return ymToast(context, l.t('chatUnavailable'));
  context.push('/chat/$id?t=${Uri.encodeComponent(title)}');
}

/// My conversations (profile → Messages).
final myChatsProvider = FutureProvider.autoDispose<List<ChatThread>>((ref) {
  ref.watch(sessionProvider.select((s) => s.loggedIn));
  return Repo.myChats();
});

/// Every user's support chat (admin panel).
final supportInboxProvider = FutureProvider.autoDispose<List<ChatThread>>((_) => Repo.myChats(supportInbox: true));

class ChatsScreen extends ConsumerWidget {
  const ChatsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    return YmScaffold(
      title: l.t('messages'),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(myChatsProvider),
        child: ChatList(provider: myChatsProvider, empty: l.t('noChats')),
      ),
    );
  }
}

/// List of threads; tapping one opens it.
class ChatList extends ConsumerWidget {
  final ProviderListenable<AsyncValue<List<ChatThread>>> provider;
  final String empty;
  final bool support;
  const ChatList({super.key, required this.provider, required this.empty, this.support = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final async = ref.watch(provider);
    final list = async.valueOrNull;
    if (list == null) {
      return async.hasError
          ? ListView(children: [YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded)])
          : const Center(child: YmSpinner());
    }
    if (list.isEmpty) {
      return ListView(children: [YmEmpty(empty, icon: Icons.chat_bubble_outline_rounded)]);
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: YmSpace.sm),
      itemCount: list.length,
      separatorBuilder: (_, __) => Divider(height: 1, color: p.line),
      itemBuilder: (_, i) {
        final c = list[i];
        final name = c.kind == 'support' && !support ? l.t('support') : (c.peerName ?? '—');
        final mine = c.lastSender != null && c.lastSender == myUid;
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: p.soft,
            child: Icon(_kindIcon(c.kind), color: p.ink, size: 20),
          ),
          title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
            '${l.t('chatKind_${c.kind}')} · ${mine ? '${l.t('you')}: ' : ''}${c.lastText ?? ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Text(l.ago(c.lastAt), style: TextStyle(fontSize: 12, color: p.muted)),
          onTap: () => context.push('/chat/${c.id}?t=${Uri.encodeComponent(name)}'),
        );
      },
    );
  }
}

IconData _kindIcon(String kind) => switch (kind) {
      'sos' => Icons.sos_rounded,
      'order' => Icons.build_outlined,
      'listing' => Icons.sell_outlined,
      _ => Icons.support_agent_rounded,
    };

/// One conversation: history, live updates, input.
class ChatScreen extends ConsumerStatefulWidget {
  final String id, title;
  const ChatScreen({super.key, required this.id, required this.title});
  @override
  ConsumerState<ChatScreen> createState() => _ChatState();
}

class _ChatState extends ConsumerState<ChatScreen> {
  final input = TextEditingController();
  final scroll = ScrollController();
  List<ChatMsg>? msgs;
  bool failed = false, sending = false;
  RealtimeChannel? _ch;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _listen();
    // Realtime can drop silently on mobile networks: a slow safety net.
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _ch?.unsubscribe();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final m = await Repo.chatMessages(widget.id);
      if (!mounted) return;
      final grew = (msgs?.length ?? 0) != m.length;
      setState(() {
        msgs = m;
        failed = false;
      });
      if (grew) _toEnd();
    } catch (_) {
      if (mounted && msgs == null) setState(() => failed = true);
    }
  }

  void _listen() {
    if (!hasSupabase) return;
    try {
      _ch = sb.channel('chat-${widget.id}')
        ..onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'chat_messages',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'chat', value: widget.id),
          callback: (p) {
            final m = Repo.msgFromRow(p.newRecord);
            final cur = msgs ?? const <ChatMsg>[];
            if (!mounted || cur.any((e) => e.id == m.id)) return;
            setState(() => msgs = [...cur, m]);
            _toEnd();
          },
        )
        ..subscribe();
    } catch (_) {}
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) {
          scroll.animateTo(scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
        }
      });

  Future<void> _send() async {
    final text = input.text.trim();
    if (text.isEmpty || sending) return;
    setState(() => sending = true);
    final err = await Repo.sendMessage(widget.id, text);
    if (!mounted) return;
    setState(() => sending = false);
    if (err != null) return ymToast(context, ref.read(l10nProvider).t(err));
    input.clear();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final list = msgs;
    final Widget body;
    if (list == null) {
      body = failed
          ? YmEmpty(l.t('errLoad'), icon: Icons.cloud_off_rounded, actionLabel: l.t('retry'), onAction: _load)
          : const Center(child: YmSpinner());
    } else if (list.isEmpty) {
      body = YmEmpty(l.t('chatEmpty'), icon: Icons.chat_bubble_outline_rounded);
    } else {
      body = ListView.builder(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(YmSpace.page, YmSpace.md, YmSpace.page, YmSpace.md),
        itemCount: list.length,
        itemBuilder: (_, i) => _Bubble(m: list[i], mine: list[i].senderId == myUid),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: SafeArea(
        child: Column(children: [
          Expanded(child: body),
          Container(
            padding: const EdgeInsets.fromLTRB(YmSpace.page, 8, 8, 8),
            decoration: BoxDecoration(color: p.surface, border: Border(top: BorderSide(color: p.line))),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: input,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(hintText: l.t('chatHint'), counterText: ''),
                  onSubmitted: (_) => _send(),
                ),
              ),
              IconButton(
                onPressed: sending ? null : _send,
                icon: sending ? const YmSpinner() : Icon(Icons.send_rounded, color: p.accent),
                tooltip: l.t('send'),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Bubble extends ConsumerWidget {
  final ChatMsg m;
  final bool mine;
  const _Bubble({required this.m, required this.mine});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(l10nProvider);
    final p = context.ym;
    final t = m.at;
    final hm = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    final today = DateUtils.isSameDay(t, DateTime.now());
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .78),
        decoration: BoxDecoration(
          color: mine ? p.accent : p.soft,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(mine ? 14 : 4),
            bottomRight: Radius.circular(mine ? 4 : 14),
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          SelectableText(m.text, style: TextStyle(color: mine ? p.onAccent : p.ink, fontSize: 15, height: 1.3)),
          const SizedBox(height: 2),
          Text(today ? hm : '${l.day(t)} $hm',
              style: TextStyle(fontSize: 11, color: (mine ? p.onAccent : p.muted).withValues(alpha: .8))),
        ]),
      ),
    );
  }
}
