// YoldashMoto · Edge Function: billing (Google Play Billing — the only
// payment channel). The app never grants anything itself: every purchase
// token is checked with the Google Play Developer API here, then applied in
// one transaction (billing_grant / subscriptions + billing_apply).
//
//   POST {action:'verify', productId, purchaseToken}   user JWT
//        → checks the purchase with Google, grants it, finishes it
//          (consume / acknowledge). Idempotent per token.
//   POST {action:'sync'}                                user JWT
//        → re-reads the caller's subscriptions from Google.
//   POST {action:'refresh'}                             x-ym-secret (pg_cron)
//        → re-reads subscriptions that are about to lapse (missed RTDN).
//   POST ?rtdn=<PLAY_RTDN_SECRET>                       Pub/Sub push
//        → Real-time developer notifications (renewals, cancels,
//          refunds, pending purchases that completed).
//
// Deploy:  supabase functions deploy billing --no-verify-jwt
// Secrets: PLAY_SERVICE_ACCOUNT (Play Console → API access, JSON key),
//          PLAY_PACKAGE_NAME (default app.yoldashmoto), PLAY_RTDN_SECRET,
//          NOTIFY_SECRET (shared with notify / private.config.notify_secret).

import { createClient, SupabaseClient } from 'npm:@supabase/supabase-js@2.45.4';
import { googleAccessToken, serviceAccountFrom } from '../_shared/google.ts';

type Kind = 'mechanic' | 'tow';
type Effect = 'vip' | 'boost' | 'top';

// The catalog. Product ids must match Play Console and lib/core/play_billing.dart.
const SUBS: Record<string, Kind> = {
  ym_mechanic_page: 'mechanic',
  ym_tow_page: 'tow',
};
const PRODUCTS: Record<string, { effect: Effect; days: number }> = {
  ym_listing_vip_7d: { effect: 'vip', days: 7 },
  ym_listing_vip_30d: { effect: 'vip', days: 30 },
  ym_listing_boost: { effect: 'boost', days: 30 }, // 1 ₼ / 30 days above the feed
  ym_page_top_7d: { effect: 'top', days: 7 },
};

// subscriptionsv2 state → subscriptions.status
const STATE: Record<string, string> = {
  SUBSCRIPTION_STATE_ACTIVE: 'active',
  SUBSCRIPTION_STATE_IN_GRACE_PERIOD: 'grace',
  SUBSCRIPTION_STATE_ON_HOLD: 'on_hold',
  SUBSCRIPTION_STATE_PAUSED: 'paused',
  SUBSCRIPTION_STATE_CANCELED: 'canceled', // auto-renew off, still paid until expiry
  SUBSCRIPTION_STATE_EXPIRED: 'expired',
  SUBSCRIPTION_STATE_PENDING: 'pending',
  SUBSCRIPTION_STATE_PENDING_PURCHASE_CANCELED: 'expired',
};
const LIVE = ['active', 'grace', 'canceled'];

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const TOKEN = /^[A-Za-z0-9._:-]{10,2048}$/;

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) => Response.json(body, { status, headers: cors });

// ───────────────────────── Google Play Developer API ─────────────────────────

const PKG = Deno.env.get('PLAY_PACKAGE_NAME') || 'app.yoldashmoto';
const API = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${PKG}`;

/** Google answered 4xx: the token is not a valid purchase of this app. */
class PlayRejected extends Error {}

async function play(path: string, method = 'GET'): Promise<Record<string, unknown>> {
  const sa = serviceAccountFrom('PLAY_SERVICE_ACCOUNT');
  if (!sa) throw new Error('PLAY_SERVICE_ACCOUNT is not set');
  const auth = await googleAccessToken(sa, 'https://www.googleapis.com/auth/androidpublisher');
  const res = await fetch(`${API}/${path}`, {
    method,
    headers: { Authorization: `Bearer ${auth}`, 'Content-Type': 'application/json' },
    body: method === 'POST' ? '{}' : undefined,
  });
  const text = await res.text();
  if (res.status >= 400 && res.status < 500 && res.status !== 429) {
    throw new PlayRejected(`play ${res.status}: ${text.slice(0, 300)}`);
  }
  if (!res.ok) throw new Error(`play ${res.status}: ${text.slice(0, 300)}`);
  return text ? JSON.parse(text) : {};
}

const enc = encodeURIComponent;

// ───────────────────────── One-time products ─────────────────────────

/** Checks a VIP / boost / top purchase, grants it once and consumes it. */
async function product(db: SupabaseClient, token: string, productId: string, caller: string | null) {
  const def = PRODUCTS[productId];
  if (!def) return { error: 'unknown_product' };
  const p = await play(`purchases/products/${enc(productId)}/tokens/${enc(token)}`);
  // 0 purchased · 1 canceled · 2 pending (cash / slow card: RTDN brings it later)
  if (p.purchaseState === 2) return { ok: true, status: 'pending' };
  if (p.purchaseState !== 0) return { error: 'not_purchased' };

  const owner = (p.obfuscatedExternalAccountId as string | undefined) ?? caller;
  if (!owner || !UUID.test(owner) || (caller && owner !== caller)) return { error: 'wrong_account' };
  const target = p.obfuscatedExternalProfileId as string | undefined;

  const { data: status, error } = await db.rpc('billing_grant', {
    p_token: token,
    p_order: (p.orderId as string | undefined) ?? null,
    p_owner: owner,
    p_product: productId,
    p_effect: def.effect,
    p_target: target && UUID.test(target) ? target : null,
    p_days: def.days,
    p_test: p.purchaseType === 0,
  });
  if (error) throw error;

  if (status === 'refunded') {
    // The listing / page is gone (or was never the buyer's): give the money back.
    if (p.orderId) {
      await play(`orders/${enc(p.orderId as string)}:refund?revoke=true`, 'POST')
        .catch((e) => console.error('refund failed', p.orderId, e));
    }
  } else if (status === 'granted' && p.consumptionState === 0) {
    // Consumed = acknowledged and buyable again. Retried on the next verify.
    await play(`purchases/products/${enc(productId)}/tokens/${enc(token)}:consume`, 'POST')
      .catch((e) => console.error('consume failed', token.slice(0, 12), e));
  }
  return { ok: true, status };
}

// ───────────────────────── Subscriptions ─────────────────────────

/** Reads a subscription token from Google and mirrors it into `subscriptions`. */
async function subscription(db: SupabaseClient, token: string, productId: string, caller: string | null) {
  const kind = SUBS[productId];
  if (!kind) return { error: 'unknown_product' };
  const s = await play(`purchases/subscriptionsv2/tokens/${enc(token)}`);
  type Item = {
    productId?: string;
    expiryTime?: string;
    autoRenewingPlan?: { autoRenewEnabled?: boolean };
    offerPhase?: { freeTrial?: unknown };
  };
  const items = (s.lineItems as Item[] | undefined) ?? [];
  const item = items.find((i) => i.productId === productId) ?? items[0];
  if (!item || item.productId !== productId) return { error: 'unknown_product' };

  const ids = s.externalAccountIdentifiers as { obfuscatedExternalAccountId?: string } | undefined;
  const owner = ids?.obfuscatedExternalAccountId ?? caller;
  if (!owner || !UUID.test(owner) || (caller && owner !== caller)) return { error: 'wrong_account' };

  const row = {
    owner,
    kind,
    status: STATE[s.subscriptionState as string] ?? 'expired',
    product_id: productId,
    purchase_token: token,
    order_id: (s.latestOrderId as string | undefined) ?? null,
    paid_until: item.expiryTime ?? null,
    auto_renew: item.autoRenewingPlan?.autoRenewEnabled === true,
    trial: item.offerPhase?.freeTrial != null,
    test: s.testPurchase != null,
  };

  // After a resubscribe Google issues a new token; late notifications about
  // the old one must not overwrite the current subscription.
  const { data: cur } = await db.from('subscriptions').select('purchase_token,paid_until,status')
    .eq('owner', owner).eq('kind', kind).maybeSingle();
  const stale = cur?.purchase_token && cur.purchase_token !== token && s.linkedPurchaseToken !== cur.purchase_token &&
    LIVE.includes(cur.status) && new Date(cur.paid_until ?? 0) > new Date(row.paid_until ?? 0);
  if (stale) return { ok: true, status: row.status, stale: true };

  const { data: saved, error } = await db.from('subscriptions').upsert(row, { onConflict: 'owner,kind' }).select().single();
  if (error) throw error;

  if (s.acknowledgementState === 'ACKNOWLEDGEMENT_STATE_PENDING' && LIVE.includes(row.status)) {
    // Unacknowledged subscriptions are refunded by Google after 3 days.
    await play(`purchases/subscriptions/${enc(productId)}/tokens/${enc(token)}:acknowledge`, 'POST')
      .catch((e) => console.error('acknowledge failed', token.slice(0, 12), e));
  }
  await apply(db, owner);
  return { ok: true, status: row.status, subscription: saved };
}

/** Opens / hides the owner's mechanic and tow pages to match their subscriptions. */
async function apply(db: SupabaseClient, owner: string) {
  const { error } = await db.rpc('billing_apply', { o: owner });
  if (error) console.error('billing_apply failed', owner, error);
}

async function verify(db: SupabaseClient, token: string, productId: string, caller: string | null) {
  if (SUBS[productId]) return await subscription(db, token, productId, caller);
  if (PRODUCTS[productId]) return await product(db, token, productId, caller);
  return { error: 'unknown_product' };
}

/** Every subscription of [owner] that has a Play token, freshly read. */
async function syncOwner(db: SupabaseClient, owner: string) {
  const { data } = await db.from('subscriptions').select('purchase_token,product_id')
    .eq('owner', owner).not('purchase_token', 'is', null);
  for (const r of data ?? []) {
    try {
      await subscription(db, r.purchase_token as string, r.product_id as string, owner);
    } catch (e) {
      if (!(e instanceof PlayRejected)) throw e;
      console.error('sync: token rejected', e.message);
    }
  }
  await apply(db, owner);
  const { data: subs } = await db.from('subscriptions').select().eq('owner', owner);
  return subs ?? [];
}

/** Hourly: subscriptions about to lapse are re-read (a missed RTDN must not hide a paid page). */
async function refresh(db: SupabaseClient) {
  const soon = new Date(Date.now() + 2 * 3600e3).toISOString();
  // Legacy rows (no Play token) cannot be re-read: they would fill the batch forever.
  const { data, error } = await db.from('subscriptions').select('owner,purchase_token,product_id')
    .in('status', LIVE).lte('paid_until', soon).not('purchase_token', 'is', null).limit(300);
  if (error) throw error;
  let checked = 0, failed = 0;
  for (const r of data ?? []) {
    try {
      await subscription(db, r.purchase_token as string, r.product_id as string, null);
      checked++;
    } catch (e) {
      failed++;
      console.error('refresh failed', r.owner, e);
    }
  }
  // Lapsed pages (incl. legacy rows without a Play token) are hidden.
  const { data: lapsed } = await db.from('subscriptions').select('owner')
    .lte('paid_until', new Date(Date.now() - 6 * 3600e3).toISOString())
    .gte('paid_until', new Date(Date.now() - 3 * 86400e3).toISOString());
  for (const r of lapsed ?? []) await apply(db, r.owner as string);
  return { checked, failed };
}

// ───────────────────────── Real-time developer notifications ─────────────────────────

type Rtdn = {
  packageName?: string;
  testNotification?: unknown;
  subscriptionNotification?: { purchaseToken: string; subscriptionId: string };
  oneTimeProductNotification?: { notificationType: number; purchaseToken: string; sku: string };
  voidedPurchaseNotification?: { purchaseToken: string; productType: number };
};

async function onRtdn(db: SupabaseClient, body: Record<string, unknown>) {
  const msg = body.message as { data?: string } | undefined;
  if (!msg?.data) return new Response('ignored');
  const n = JSON.parse(atob(msg.data)) as Rtdn;
  if (n.packageName && n.packageName !== PKG) return new Response('other package');
  if (n.testNotification) return new Response('ok');
  try {
    if (n.subscriptionNotification) {
      const { purchaseToken, subscriptionId } = n.subscriptionNotification;
      await subscription(db, purchaseToken, subscriptionId, null);
    } else if (n.oneTimeProductNotification?.notificationType === 1) {
      // ONE_TIME_PRODUCT_PURCHASED — e.g. a pending (cash) payment completed
      // while the app was closed.
      const { purchaseToken, sku } = n.oneTimeProductNotification;
      await product(db, purchaseToken, sku, null);
    } else if (n.voidedPurchaseNotification) {
      // Refund / chargeback.
      const { purchaseToken, productType } = n.voidedPurchaseNotification;
      if (productType === 1) {
        const { data: sub } = await db.from('subscriptions').select('product_id')
          .eq('purchase_token', purchaseToken).maybeSingle();
        if (sub) await subscription(db, purchaseToken, sub.product_id as string, null);
      } else {
        const { error } = await db.rpc('billing_void', { p_token: purchaseToken });
        if (error) throw error;
      }
    }
  } catch (e) {
    // A token Google rejects will never become valid: do not make Pub/Sub retry it.
    if (e instanceof PlayRejected) {
      console.error('rtdn: token rejected', e.message);
      return new Response('rejected');
    }
    throw e;
  }
  return new Response('ok');
}

// ───────────────────────── Entry ─────────────────────────

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return json({ error: 'method' }, 405);

  const supaUrl = Deno.env.get('SUPABASE_URL')!;
  const db = createClient(supaUrl, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, { auth: { persistSession: false } });
  try {
    const body = await req.json().catch(() => ({})) as Record<string, unknown>;

    // Pub/Sub push subscription: https://…/functions/v1/billing?rtdn=<secret>
    const rtdn = new URL(req.url).searchParams.get('rtdn');
    if (rtdn != null) {
      const secret = Deno.env.get('PLAY_RTDN_SECRET');
      if (!secret || rtdn !== secret) return json({ error: 'forbidden' }, 403);
      return await onRtdn(db, body);
    }

    if (body.action === 'refresh') {
      const secret = Deno.env.get('NOTIFY_SECRET');
      if (!secret || req.headers.get('x-ym-secret') !== secret) return json({ error: 'forbidden' }, 403);
      return json(await refresh(db));
    }

    const jwtClient = createClient(supaUrl, Deno.env.get('SUPABASE_ANON_KEY')!, {
      global: { headers: { Authorization: req.headers.get('Authorization') ?? '' } },
      auth: { persistSession: false },
    });
    const { data: { user } } = await jwtClient.auth.getUser();
    if (!user) return json({ error: 'unauthorized' }, 401);

    switch (body.action) {
      case 'verify': {
        const token = body.purchaseToken, productId = body.productId;
        if (typeof token !== 'string' || !TOKEN.test(token) || typeof productId !== 'string') {
          return json({ error: 'bad_request' }, 400);
        }
        try {
          const r = await verify(db, token, productId, user.id);
          if ('error' in r) return json(r, r.error === 'wrong_account' ? 403 : 400);
          return json(r);
        } catch (e) {
          if (e instanceof PlayRejected) {
            console.error('verify: token rejected', e.message);
            return json({ error: 'bad_token' }, 409);
          }
          throw e;
        }
      }
      case 'sync':
        return json({ subscriptions: await syncOwner(db, user.id) });
      default:
        return json({ error: 'bad_request' }, 400);
    }
  } catch (e) {
    console.error('billing failed', e);
    return json({ error: 'server' }, 500);
  }
});
