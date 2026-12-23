// Sign in with Apple: revoke a user's token when the account is deleted
// (App Store rule 5.1.1(v)). The app sends a fresh authorization code, so no
// Apple token is ever stored.
//
// Secrets: APPLE_SIGNIN_KEY (text of the .p8 file), APPLE_SIGNIN_KEY_ID.

const TEAM_ID = '5229L8GD9R';
const CLIENT_ID = 'app.yoldashmoto'; // native app: the bundle id
const APPLE = 'https://appleid.apple.com';

const enc = new TextEncoder();
function b64url(data: ArrayBuffer | string): string {
  const bytes = typeof data === 'string' ? enc.encode(data) : new Uint8Array(data);
  let s = '';
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

export async function appleClientSecret(p8: string, keyId: string, now = Math.floor(Date.now() / 1000)): Promise<string> {
  const pem = p8.replace(/-----[^-]+-----/g, '').replace(/\\n|\s+/g, '');
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign']);
  const head = b64url(JSON.stringify({ alg: 'ES256', kid: keyId }));
  const body = b64url(JSON.stringify({ iss: TEAM_ID, iat: now, exp: now + 300, aud: APPLE, sub: CLIENT_ID }));
  const sig = await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, enc.encode(`${head}.${body}`));
  return `${head}.${body}.${b64url(sig)}`;
}

function subOf(idToken: string | undefined): string | null {
  try {
    const p = idToken!.split('.')[1].replace(/-/g, '+').replace(/_/g, '/');
    return (JSON.parse(atob(p.padEnd(Math.ceil(p.length / 4) * 4, '='))) as { sub?: string }).sub ?? null;
  } catch {
    return null;
  }
}

async function post(path: string, form: Record<string, string>): Promise<Response> {
  const res = await fetch(`${APPLE}${path}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams(form),
    signal: AbortSignal.timeout(8000),
  });
  if (!res.ok) {
    const e = await res.json().catch(() => ({})) as { error?: string };
    throw new Error(`apple ${path} ${res.status} ${e.error ?? ''}`);
  }
  return res;
}

/** Trades [code] for a token and revokes it. [sub] is the account's Apple id:
 *  a code from somebody else's Apple account is refused. */
export async function revokeApple(code: string, sub: string, p8: string, keyId: string): Promise<void> {
  const base = { client_id: CLIENT_ID, client_secret: await appleClientSecret(p8.trim(), keyId.trim()) };
  const t = await (await post('/auth/token', { ...base, code, grant_type: 'authorization_code' })).json() as
    { refresh_token?: string; id_token?: string };
  if (subOf(t.id_token) !== sub) throw new Error('apple: another Apple account');
  if (!t.refresh_token) throw new Error('apple: no refresh token');
  await post('/auth/revoke', { ...base, token: t.refresh_token, token_type_hint: 'refresh_token' });
}
