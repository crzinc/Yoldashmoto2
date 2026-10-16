// YoldashMoto · Edge Function: delete-user
// POST /functions/v1/delete-user  { user_id?: string }
// - Regular user: deletes OWN account (auth JWT required).
// - Admin (profiles.is_admin): may delete any user_id.
// Client CANNOT delete auth.users directly (needs service_role) —
// ProfileScreen files a complaints/account_deletion row and calls this.
//
// Deploy: supabase functions deploy delete-user
// Secrets: supabase secrets set SUPABASE_URL=... SUPABASE_SERVICE_ROLE_KEY=...

import { serve } from 'https://deno.land/std@0.177.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  try {
    const url = Deno.env.get('SUPABASE_URL')!;
    const anon = Deno.env.get('SUPABASE_ANON_KEY')!;
    const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
    if (!url || !service) throw new Error('missing secrets');

    // Caller identity from JWT.
    const jwtClient = createClient(url, anon, {
      global: { headers: { Authorization: req.headers.get('Authorization') ?? '' } },
    });
    const { data: { user }, error: userErr } = await jwtClient.auth.getUser();
    if (userErr || !user) {
      return Response.json({ error: 'unauthorized' }, { status: 401, headers: cors });
    }

    const body = await req.json().catch(() => ({}));
    const target = (body.user_id as string | undefined) ?? user.id;

    const admin = createClient(url, service);
    const { data: caller } = await admin.from('profiles').select('is_admin').eq('id', user.id).maybeSingle();
    const isAdmin = (caller as { is_admin?: boolean } | null)?.is_admin === true;
    if (target !== user.id && !isAdmin) {
      return Response.json({ error: 'forbidden' }, { status: 403, headers: cors });
    }

    // 1. Best-effort: remove owned storage objects (avatars/listings/sos-photos/docs).
    try {
      for (const bucket of ['avatars', 'sos-photos', 'listings', 'docs']) {
        const { data: objs } = await admin.storage.from(bucket).list(target);
        if (objs?.length) {
          await admin.storage.from(bucket).remove(objs.map((o) => `${target}/${o.name}`));
        }
      }
    } catch { /* non-fatal */ }

    // 2. Delete profile row (cascades: bikes, mechanic/tow, listings, favorites).
    await admin.from('profiles').delete().eq('id', target);
    await admin.from('admin_logs').insert({ admin: user.id, action: 'delete_user', ref: target });

    // 3. Delete the auth user itself.
    const { error: delErr } = await admin.auth.admin.deleteUser(target);
    if (delErr) throw delErr;

    return Response.json({ ok: true }, { headers: cors });
  } catch (e) {
    return Response.json({ error: String(e) }, { status: 500, headers: cors });
  }
});
