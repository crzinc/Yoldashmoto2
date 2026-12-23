// YoldashMoto · Edge Function: delete-user
// POST /functions/v1/delete-user  { user_id?: string, apple_code?: string }
// - Regular user: deletes OWN account (auth JWT required).
// - Admin (profiles.is_admin): may delete any user_id.
// Client CANNOT delete auth.users directly (needs service_role).
//
// Deploy: supabase functions deploy delete-user
// SUPABASE_URL / SUPABASE_ANON_KEY / SUPABASE_SERVICE_ROLE_KEY are injected
// by the platform. APPLE_SIGNIN_KEY / APPLE_SIGNIN_KEY_ID: see _shared/apple.ts.

import { createClient, SupabaseClient } from 'npm:@supabase/supabase-js@2.45.4';
import { revokeApple } from '../_shared/apple.ts';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) => Response.json(body, { status, headers: cors });
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Every object under `<uid>/` in a bucket (paginated, recursive). */
async function listAll(admin: SupabaseClient, bucket: string, prefix: string): Promise<string[]> {
  const out: string[] = [];
  for (let offset = 0; ; offset += 100) {
    const { data, error } = await admin.storage.from(bucket).list(prefix, { limit: 100, offset });
    if (error || !data?.length) break;
    for (const o of data) {
      const path = `${prefix}/${o.name}`;
      // Folders come back without an id.
      if (o.id == null) out.push(...await listAll(admin, bucket, path));
      else out.push(path);
    }
    if (data.length < 100) break;
  }
  return out;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return json({ error: 'method' }, 405);
  try {
    const url = Deno.env.get('SUPABASE_URL')!;
    const anon = Deno.env.get('SUPABASE_ANON_KEY')!;
    const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;

    // Caller identity from JWT.
    const jwtClient = createClient(url, anon, {
      global: { headers: { Authorization: req.headers.get('Authorization') ?? '' } },
      auth: { persistSession: false },
    });
    const { data: { user }, error: userErr } = await jwtClient.auth.getUser();
    if (userErr || !user) return json({ error: 'unauthorized' }, 401);

    const body = await req.json().catch(() => ({}));
    const target = (body.user_id as string | undefined) ?? user.id;
    if (!UUID.test(target)) return json({ error: 'bad_request' }, 400);

    const admin = createClient(url, service, { auth: { persistSession: false } });
    const { data: caller } = await admin.from('profiles').select('is_admin').eq('id', user.id).maybeSingle();
    const isAdmin = (caller as { is_admin?: boolean } | null)?.is_admin === true;
    if (target !== user.id && !isAdmin) return json({ error: 'forbidden' }, 403);

    // Audit first, while the admin's own profile row still exists.
    if (target !== user.id) {
      await admin.from('admin_logs').insert({ admin: user.id, action: 'delete_user', ref: target });
    }

    // 0. Sign in with Apple: withdraw the app's access. A failure is logged
    //    and never stops the deletion.
    let appleRevoked: boolean | undefined;
    const apple = user.identities?.find((i) => i.provider === 'apple');
    const sub = (apple?.identity_data?.sub as string | undefined) ?? apple?.id;
    if (target === user.id && sub && typeof body.apple_code === 'string' && body.apple_code) {
      appleRevoked = false;
      try {
        const key = Deno.env.get('APPLE_SIGNIN_KEY');
        const kid = Deno.env.get('APPLE_SIGNIN_KEY_ID');
        if (!key || !kid) throw new Error('apple: key not set');
        await revokeApple(body.apple_code, sub, key, kid);
        appleRevoked = true;
      } catch (e) {
        console.error('apple revoke failed', (e as Error).message);
      }
    }

    // 1. Owned storage objects (avatars / SOS photos / listings / docs).
    for (const bucket of ['avatars', 'sos-photos', 'listings', 'docs']) {
      try {
        const paths = await listAll(admin, bucket, target);
        for (let i = 0; i < paths.length; i += 100) {
          await admin.storage.from(bucket).remove(paths.slice(i, i + 100));
        }
      } catch (e) {
        console.error('storage cleanup failed', bucket, e);
      }
    }

    // 2. Auth user; profiles (and bikes, listings, tokens, …) cascade from it.
    const { error: delErr } = await admin.auth.admin.deleteUser(target);
    if (delErr) throw delErr;

    return json({ ok: true, apple_revoked: appleRevoked });
  } catch (e) {
    console.error('delete-user failed', e);
    return json({ error: 'internal' }, 500);
  }
});
