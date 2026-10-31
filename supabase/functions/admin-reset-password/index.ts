// YoldashMoto · Edge Function: admin-reset-password
// POST { user_id: string, password: string } — admin only.
// Accounts are username + password (no SMS / e-mail), so a forgotten
// password is restored by support: the admin sets a temporary password
// and tells the user, who changes it in Profile → Change password.
//
// Deploy: supabase functions deploy admin-reset-password

import { createClient } from 'npm:@supabase/supabase-js@2.45.4';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) => Response.json(body, { status, headers: cors });
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (req.method !== 'POST') return json({ error: 'method' }, 405);
  try {
    const url = Deno.env.get('SUPABASE_URL')!;
    const jwtClient = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
      global: { headers: { Authorization: req.headers.get('Authorization') ?? '' } },
      auth: { persistSession: false },
    });
    const { data: { user } } = await jwtClient.auth.getUser();
    if (!user) return json({ error: 'unauthorized' }, 401);

    const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
      auth: { persistSession: false },
    });
    const { data: me } = await admin.from('profiles').select('is_admin').eq('id', user.id).maybeSingle();
    if (me?.is_admin !== true) return json({ error: 'forbidden' }, 403);

    const body = await req.json().catch(() => ({}));
    const target = String(body.user_id ?? '');
    const password = String(body.password ?? '');
    if (!UUID.test(target) || password.length < 6 || password.length > 72) {
      return json({ error: 'bad_request' }, 400);
    }

    const { error } = await admin.auth.admin.updateUserById(target, { password });
    if (error) throw error;
    // End every session of the old password (auth.admin.signOut takes the
    // user's own JWT, not an id, so the sessions are removed in SQL).
    const { error: revokeErr } = await admin.rpc('revoke_sessions', { u: target });
    if (revokeErr) console.error('revoke_sessions failed', target, revokeErr);
    await admin.from('admin_logs').insert({ admin: user.id, action: 'reset_password', ref: target });
    return json({ ok: true });
  } catch (e) {
    console.error('admin-reset-password failed', e);
    return json({ error: 'internal' }, 500);
  }
});
