// FCM HTTP v1 sender. Secret FCM_SERVICE_ACCOUNT = the Firebase service
// account JSON (Project settings → Service accounts → Generate key).

import { googleAccessToken, ServiceAccount, serviceAccountFrom } from './google.ts';

export function serviceAccount(): ServiceAccount | null {
  return serviceAccountFrom('FCM_SERVICE_ACCOUNT');
}

const accessToken = (sa: ServiceAccount) => googleAccessToken(sa, 'https://www.googleapis.com/auth/firebase.messaging');

export type Push = { title: string; body: string; route?: string; urgent?: boolean };

/** Sends one push per token. Returns tokens FCM reported as dead. */
export async function sendPush(sa: ServiceAccount, tokens: string[], p: Push): Promise<string[]> {
  if (!tokens.length) return [];
  const auth = await accessToken(sa);
  const dead: string[] = [];
  await Promise.all(tokens.map(async (token) => {
    const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${auth}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        message: {
          token,
          notification: { title: p.title, body: p.body },
          data: p.route ? { route: p.route } : {},
          android: {
            priority: 'HIGH',
            notification: { channel_id: 'ym_high', sound: 'default' },
          },
          apns: {
            headers: { 'apns-priority': '10' },
            payload: {
              aps: {
                sound: 'default',
                ...(p.urgent ? { 'interruption-level': 'time-sensitive' } : {}),
              },
            },
          },
        },
      }),
    });
    if (res.status === 404 || res.status === 400) {
      const t = await res.text();
      if (t.includes('UNREGISTERED') || t.includes('INVALID_ARGUMENT')) dead.push(token);
    }
  }));
  return dead;
}
