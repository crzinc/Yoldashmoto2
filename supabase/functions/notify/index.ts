// YoldashMoto · Edge Function: notify
// Called by the ym_notify() DB trigger (pg_net) on:
//   sos_events INSERT/status UPDATE, sos_responders INSERT,
//   mechanic_orders INSERT/status UPDATE, chat_messages INSERT,
//   listing_comments INSERT, forum_replies INSERT, listings INSERT.
// Wakes up devices with FCM (works when the app is closed). Emergency
// contacts hear about an SOS through the app too: no paid SMS.
//
// Deploy:  supabase functions deploy notify --no-verify-jwt
// Secrets: NOTIFY_SECRET (same value as private.config.notify_secret),
//          FCM_SERVICE_ACCOUNT.

import { createClient, SupabaseClient } from 'npm:@supabase/supabase-js@2.45.4';
import { Push, sendPush, serviceAccount } from '../_shared/fcm.ts';

type Lang = 'az' | 'ru' | 'en';
type Row = Record<string, unknown>;
type Payload = { table: string; op: 'INSERT' | 'UPDATE'; record: Row; old?: Row | null; lat?: number; lng?: number };

const T: Record<string, Record<Lang, string>> = {
  sosNearby: { az: 'Yaxınlıqda SOS', ru: 'SOS рядом', en: 'SOS nearby' },
  crashNearby: { az: '🚨 Yaxınlıqda qəza', ru: '🚨 Авария рядом', en: '🚨 Crash nearby' },
  fleetCrash: { az: '🚨 Kuryerin qəzası', ru: '🚨 Авария курьера', en: '🚨 Courier crash' },
  fleetSos: { az: 'Kuryerin SOS-u', ru: 'SOS курьера', en: 'Courier SOS' },
  fleetBody: { az: '{name} kömək istəyir. Xəritədə açın.', ru: '{name} просит помощи. Откройте карту.', en: '{name} needs help. Open the map.' },
  helpComing: { az: 'Kömək gəlir', ru: 'Помощь едет', en: 'Help is coming' },
  helpComingBody: { az: 'Bir motosikletçi sizə tərəf gəlir', ru: 'Райдер едет к вам', en: 'A rider is on the way to you' },
  sosClosed: { az: 'SOS bağlandı', ru: 'SOS закрыт', en: 'SOS closed' },
  sosClosedBody: { az: 'Siqnal artıq aktual deyil. Təşəkkürlər!', ru: 'Сигнал больше не актуален. Спасибо!', en: 'The signal is no longer active. Thank you!' },
  newOrder: { az: 'Yeni sifariş', ru: 'Новый заказ', en: 'New order' },
  order: { az: 'Usta çağırışı', ru: 'Вызов мастера', en: 'Mechanic call' },
  orderCancelled: { az: 'Sifariş ləğv edildi', ru: 'Заказ отменён', en: 'Order cancelled' },
  orderClosed: { az: 'Sifariş bağlandı', ru: 'Заказ закрыт', en: 'Order closed' },
  st_accepted: { az: 'Usta sifarişi qəbul etdi', ru: 'Мастер принял заказ', en: 'A mechanic accepted your order' },
  st_onTheWay: { az: 'Usta yoldadır', ru: 'Мастер в пути', en: 'The mechanic is on the way' },
  st_arrived: { az: 'Usta gəldi', ru: 'Мастер на месте', en: 'The mechanic has arrived' },
  st_inProgress: { az: 'Təmir başladı', ru: 'Ремонт начат', en: 'Repair started' },
  st_completed: { az: 'İş bitdi — təsdiqləyin', ru: 'Работа выполнена — подтвердите', en: 'Work done — please confirm' },
  st_noMechanic: { az: 'Usta tapılmadı', ru: 'Мастер не найден', en: 'No mechanic found' },
  support: { az: 'Dəstək', ru: 'Поддержка', en: 'Support' },
  newComment: { az: 'Elanınıza yeni şərh', ru: 'Новый комментарий к объявлению', en: 'New comment on your ad' },
  st_searching: { az: 'Usta imtina etdi, yenisini axtarırıq', ru: 'Мастер отказался, ищем другого', en: 'The mechanic dropped out, searching again' },
  forumReply: { az: 'Yazınıza cavab', ru: 'Ответ на ваш вопрос', en: 'New answer to your post' },
  forumReplyUsta: { az: '🔧 Usta yazınıza cavab verdi', ru: '🔧 Мастер ответил на ваш вопрос', en: '🔧 A mechanic answered your post' },
  contactCrash: { az: '🚨 {name} qəza keçirmiş ola bilər', ru: '🚨 {name}, возможно, попал(а) в аварию', en: '🚨 {name} may have crashed' },
  contactSos: { az: '🆘 {name} kömək istəyir', ru: '🆘 {name} просит помощи', en: '🆘 {name} needs help' },
  contactCrashBody: { az: 'Siz onun təcili kontaktısınız. Yerini xəritədə açın və zəng edin.', ru: 'Вы — его/её экстренный контакт. Откройте место на карте и позвоните.', en: "You're their emergency contact. Open the location and call them." },
  savedSearch: { az: '🔔 Yeni elan: {label}', ru: '🔔 Новое объявление: {label}', en: '🔔 New listing: {label}' },
  forumReplyToYou: { az: 'Cavabınıza cavab yazdılar', ru: 'Вам ответили на форуме', en: 'Someone replied to you' },
};

const PROBLEMS: Record<string, Record<Lang, string>> = {
  petrol: { az: '⛽ Benzinli', ru: '⛽ Бензиновый', en: '⛽ Petrol' },
  electric: { az: '⚡ Elektrikli', ru: '⚡ Электрический', en: '⚡ Electric' },
  // Rows saved before engine types.
  chain: { az: 'Zəncir', ru: 'Цепь', en: 'Chain' },
  fuel: { az: 'Yanacaq bitdi', ru: 'Кончился бензин', en: 'Out of fuel' },
  tire: { az: 'Təkər', ru: 'Шина', en: 'Flat tire' },
  battery: { az: 'Akkumulyator', ru: 'Аккумулятор', en: 'Battery' },
  brake: { az: 'Əyləc', ru: 'Тормоза', en: 'Brakes' },
  engine: { az: 'Mühərrik', ru: 'Двигатель', en: 'Engine' },
  start: { az: 'Mühərrik işə düşmür', ru: 'Не заводится', en: "Won't start" },
  cable: { az: 'Tros', ru: 'Трос', en: 'Cable' },
  accident: { az: 'Qəza', ru: 'Авария', en: 'Accident' },
  other: { az: 'Digər', ru: 'Другое', en: 'Other' },
};

const lang = (v: unknown): Lang => (v === 'ru' || v === 'en' ? v : 'az');
const tr = (k: string, l: Lang) => T[k]?.[l] ?? T[k]?.en ?? k;
const problem = (id: unknown, l: Lang) => PROBLEMS[String(id)]?.[l] ?? String(id ?? '');
const km = (d: number) => (d < 1 ? `${Math.round(d * 1000)} m` : `${d.toFixed(d < 10 ? 1 : 0)} km`);

type Target = { user_id: string; lang: string | null; dist_km?: number | null; courier_name?: string | null };

async function tokensOf(db: SupabaseClient, users: string[]): Promise<Map<string, string[]>> {
  const out = new Map<string, string[]>();
  if (!users.length) return out;
  const { data } = await db.from('device_tokens').select('token,user_id').in('user_id', users);
  for (const r of data ?? []) {
    const list = out.get(r.user_id) ?? [];
    list.push(r.token);
    out.set(r.user_id, list);
  }
  return out;
}

async function langsOf(db: SupabaseClient, users: string[]): Promise<Target[]> {
  if (!users.length) return [];
  const { data } = await db.from('profiles').select('id,lang').in('id', users);
  return (data ?? []).map((r) => ({ user_id: r.id, lang: r.lang }));
}

/** One push per target, localized via [build]. Prunes dead tokens. */
async function fanout(db: SupabaseClient, targets: Target[], build: (t: Target, l: Lang) => Push) {
  const sa = serviceAccount();
  if (!sa || !targets.length) return 0;
  const tokens = await tokensOf(db, targets.map((t) => t.user_id));
  let sent = 0;
  const dead: string[] = [];
  for (const t of targets) {
    const list = tokens.get(t.user_id);
    if (!list?.length) continue;
    dead.push(...await sendPush(sa, list, build(t, lang(t.lang))));
    sent += list.length;
  }
  if (dead.length) await db.from('device_tokens').delete().in('token', dead);
  return sent;
}

async function onSosInsert(db: SupabaseClient, p: Payload) {
  const r = p.record;
  const auto = r.auto === true;
  const { data: targets } = await db.rpc('sos_push_targets', { s: r.id });
  await fanout(db, (targets ?? []) as Target[], (t, l) => ({
    title: tr(auto ? 'crashNearby' : 'sosNearby', l),
    body: [((r.problem_ids as string[] | null)?.length ? (r.problem_ids as string[]) : [r.problem_id]).map((x) => problem(x, l)).join(', '), t.dist_km != null ? km(Number(t.dist_km)) : null].filter(Boolean).join(' · '),
    route: `/sos/view/${r.id}`,
    urgent: true,
  }));

  // The sender's fleet owner (courier agency) hears about it too.
  const { data: owners } = await db.rpc('fleet_sos_targets', { s: r.id });
  await fanout(db, (owners ?? []) as Target[], (t, l) => ({
    title: tr(auto ? 'fleetCrash' : 'fleetSos', l),
    body: tr('fleetBody', l).replace('{name}', t.courier_name ?? ''),
    route: '/fleet',
    urgent: true,
  }));

  // The sender's emergency contacts (after a crash the rider may be unconscious).
  if (r.sender) {
    const { data: me } = await db.from('profiles')
      .select('name,lang,emergency_contacts').eq('id', r.sender).maybeSingle();
    const contacts = ((me?.emergency_contacts as string[] | null) ?? []).slice(0, 5);
    if (!contacts.length) return;
    const name = (me?.name as string | null) || '';

    // Contacts with a YoldashMoto account get a loud push (no paid SMS).
    const { data: users } = await db.from('profiles').select('id,lang').in('phone', contacts).neq('id', r.sender);
    await fanout(db, (users ?? []).map((u) => ({ user_id: u.id, lang: u.lang })), (_t, l) => ({
      title: tr(auto ? 'contactCrash' : 'contactSos', l).replace('{name}', name),
      body: tr('contactCrashBody', l),
      route: `/sos/view/${r.id}`,
      urgent: true,
    }));
  }
}

async function onSosClosed(db: SupabaseClient, p: Payload) {
  const { data } = await db.from('sos_responders').select('rider').eq('sos', p.record.id);
  const targets = await langsOf(db, (data ?? []).map((r) => r.rider as string));
  await fanout(db, targets, (_t, l) => ({ title: tr('sosClosed', l), body: tr('sosClosedBody', l) }));
}

async function onResponder(db: SupabaseClient, p: Payload) {
  const { data: sos } = await db.from('sos_events').select('sender').eq('id', p.record.sos).maybeSingle();
  if (!sos?.sender || sos.sender === p.record.rider) return;
  const targets = await langsOf(db, [sos.sender as string]);
  await fanout(db, targets, (_t, l) => ({
    title: tr('helpComing', l), body: tr('helpComingBody', l), route: '/sos/track', urgent: true,
  }));
}

/** A searching order: wake up the online mechanics around it. */
async function onOrderInsert(db: SupabaseClient, p: Payload) {
  const r = p.record;
  const { data: targets } = await db.rpc('order_push_targets', { o: r.id });
  await fanout(db, (targets ?? []) as Target[], (_t, l) => ({
    title: tr('newOrder', l),
    body: `${problem(r.problem_id, l)} · ~${r.price_approx ?? 15} ₼`,
    route: '/work',
    urgent: true,
  }));
}

// Statuses set by the mechanic (or the server) → tell the rider.
const RIDER_STATUSES = new Set(['accepted', 'onTheWay', 'arrived', 'inProgress', 'completed', 'noMechanic']);

async function onOrderUpdate(db: SupabaseClient, p: Payload) {
  const r = p.record, old = p.old ?? {};
  const status = String(r.status);
  const released = status === 'searching' && old.mechanic != null && r.mechanic == null;
  // Searching again (retry after "no mechanic", released by the mechanic,
  // wider radius): mechanics hear about it like a new order.
  if (status === 'searching' && r.mechanic == null &&
      (old.status !== 'searching' || released || old.radius_km !== r.radius_km)) {
    await onOrderInsert(db, p);
  }
  if (r.rider && (RIDER_STATUSES.has(status) || released)) {
    const targets = await langsOf(db, [r.rider as string]);
    await fanout(db, targets, (_t, l) => ({
      title: tr('order', l), body: tr(`st_${status}`, l), route: '/call/track',
    }));
  }
  // Rider cancelled / confirmed → tell the assigned mechanic.
  if ((status === 'cancelled' || status === 'closed') && r.mechanic) {
    const { data: mp } = await db.from('mechanic_profiles').select('owner').eq('id', r.mechanic).maybeSingle();
    if (mp?.owner) {
      const targets = await langsOf(db, [mp.owner as string]);
      await fanout(db, targets, (_t, l) => ({
        title: tr(status === 'cancelled' ? 'orderCancelled' : 'orderClosed', l),
        body: status === 'cancelled' ? String(r.cancel_reason ?? '') : '✓',
        route: '/work',
      }));
    }
  }
}

const cut = (v: unknown, n: number) => { const t = String(v ?? ''); return t.length > n ? `${t.slice(0, n - 1)}…` : t; };

/** New chat message → the other side (support: user → every admin, admin → user). */
async function onChatMessage(db: SupabaseClient, p: Payload) {
  const m = p.record;
  const { data: c } = await db.from('chats').select('id,kind,a,b').eq('id', m.chat).maybeSingle();
  if (!c) return;
  let users: string[];
  if (c.kind === 'support') {
    if (m.sender === c.a) {
      const { data } = await db.from('profiles').select('id').eq('is_admin', true);
      users = (data ?? []).map((r) => r.id as string);
    } else {
      users = [c.a as string];
    }
  } else {
    users = [c.a, c.b].filter((u) => u && u !== m.sender) as string[];
  }
  users = users.filter((u) => u !== m.sender);
  if (!users.length) return;
  const { data: from } = await db.from('profiles').select('name').eq('id', m.sender).maybeSingle();
  const targets = await langsOf(db, users);
  await fanout(db, targets, (_t, l) => ({
    title: c.kind === 'support' && m.sender !== c.a ? tr('support', l) : String(from?.name ?? 'YoldashMoto'),
    body: cut(m.text, 120),
    route: `/chat/${c.id}`,
  }));
}

/** Comment under an ad → the seller. */
async function onListingComment(db: SupabaseClient, p: Payload) {
  const r = p.record;
  const { data: li } = await db.from('listings').select('seller').eq('id', r.listing).maybeSingle();
  if (!li?.seller || li.seller === r.author) return;
  const targets = await langsOf(db, [li.seller as string]);
  await fanout(db, targets, (_t, l) => ({
    title: tr('newComment', l), body: cut(r.text, 120), route: `/listing/${r.listing}`,
  }));
}

/** Forum reply → the post author, and the author of the answer replied to. */
// A new listing: everyone whose saved search it matches.
async function onListingInsert(db: SupabaseClient, p: Payload) {
  const r = p.record;
  if (r.blocked === true) return;
  const { data } = await db.rpc('saved_search_targets', { l: r.id });
  const rows = (data ?? []) as { user_id: string; lang: string | null; label: string }[];
  const label = new Map(rows.map((x) => [x.user_id, x.label]));
  await fanout(db, rows.map((x) => ({ user_id: x.user_id, lang: x.lang })), (t, l) => ({
    title: tr('savedSearch', l).replace('{label}', label.get(t.user_id) ?? ''),
    body: `${r.title ?? ''} · ${r.price_azn ?? ''} ₼`,
    route: `/listing/${r.id}`,
  }));
}

async function onForumReply(db: SupabaseClient, p: Payload) {
  const r = p.record;
  const { data: post } = await db.from('forum_posts').select('author').eq('id', r.post).maybeSingle();
  let parentAuthor: string | null = null;
  if (r.parent) {
    const { data: pr } = await db.from('forum_replies').select('author').eq('id', r.parent).maybeSingle();
    parentAuthor = (pr?.author as string | null) ?? null;
  }
  const { data: usta } = await db.from('mechanic_profiles').select('id')
    .eq('owner', r.author).eq('status', 'approved').maybeSingle();
  const route = `/forum/${r.post}`;
  const owner = post?.author as string | undefined;
  if (owner && owner !== r.author) {
    await fanout(db, await langsOf(db, [owner]), (_t, l) => ({
      title: tr(usta ? 'forumReplyUsta' : 'forumReply', l), body: cut(r.text, 120), route,
    }));
  }
  if (parentAuthor && parentAuthor !== r.author && parentAuthor !== owner) {
    await fanout(db, await langsOf(db, [parentAuthor]), (_t, l) => ({
      title: tr('forumReplyToYou', l), body: cut(r.text, 120), route,
    }));
  }
}

Deno.serve(async (req) => {
  const secret = Deno.env.get('NOTIFY_SECRET');
  if (req.method !== 'POST' || !secret || req.headers.get('x-ym-secret') !== secret) {
    return new Response('forbidden', { status: 403 });
  }
  let p: Payload;
  try {
    p = await req.json();
  } catch {
    return new Response('bad json', { status: 400 });
  }
  const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
    auth: { persistSession: false },
  });
  try {
    if (p.table === 'sos_events' && p.op === 'INSERT') await onSosInsert(db, p);
    else if (p.table === 'sos_events' && p.op === 'UPDATE' &&
      ['resolved', 'expired'].includes(String(p.record.status))) await onSosClosed(db, p);
    else if (p.table === 'sos_responders' && p.op === 'INSERT') await onResponder(db, p);
    else if (p.table === 'mechanic_orders' && p.op === 'INSERT') await onOrderInsert(db, p);
    else if (p.table === 'mechanic_orders' && p.op === 'UPDATE') await onOrderUpdate(db, p);
    else if (p.table === 'chat_messages' && p.op === 'INSERT') await onChatMessage(db, p);
    else if (p.table === 'listing_comments' && p.op === 'INSERT') await onListingComment(db, p);
    else if (p.table === 'forum_replies' && p.op === 'INSERT') await onForumReply(db, p);
    else if (p.table === 'listings' && p.op === 'INSERT') await onListingInsert(db, p);
    return Response.json({ ok: true });
  } catch (e) {
    console.error('notify failed', p.table, p.op, e);
    return Response.json({ ok: false }, { status: 500 });
  }
});
