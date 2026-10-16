// Server-side SMS (crash alerts to emergency contacts). Twilio-compatible.
// Secrets: TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN, TWILIO_FROM (or
// TWILIO_MESSAGING_SERVICE_SID). Without them SMS is skipped (the app
// still opens the SMS composer as a fallback).

export function smsConfigured(): boolean {
  return !!(Deno.env.get('TWILIO_ACCOUNT_SID') && Deno.env.get('TWILIO_AUTH_TOKEN') &&
    (Deno.env.get('TWILIO_FROM') || Deno.env.get('TWILIO_MESSAGING_SERVICE_SID')));
}

export async function sendSms(to: string, body: string): Promise<boolean> {
  const sid = Deno.env.get('TWILIO_ACCOUNT_SID')!;
  const tok = Deno.env.get('TWILIO_AUTH_TOKEN')!;
  const from = Deno.env.get('TWILIO_FROM');
  const svc = Deno.env.get('TWILIO_MESSAGING_SERVICE_SID');
  const form = new URLSearchParams({ To: to, Body: body });
  if (svc) form.set('MessagingServiceSid', svc);
  else form.set('From', from!);
  const res = await fetch(`https://api.twilio.com/2010-04-01/Accounts/${sid}/Messages.json`, {
    method: 'POST',
    headers: {
      Authorization: `Basic ${btoa(`${sid}:${tok}`)}`,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body: form,
  });
  return res.ok;
}
