// send-study-reminders: called on a schedule (every 5 minutes) to deliver
// due study reminders, and the learners' date reminders, as Web Push
// notifications.
//
// Required secrets (supabase secrets set ...):
//   WEB_PUSH_VAPID_PUBLIC_KEY, WEB_PUSH_VAPID_PRIVATE_KEY, WEB_PUSH_SUBJECT
//   (mailto: or https: contact URL), REMINDER_CRON_SECRET.
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided by the platform.
//
// The gates are enforced in SQL: with learning.study_reminders OFF,
// claim_due_study_reminders returns no rows; with it or
// learning.deadline_reminders OFF, claim_due_deadline_reminders returns none.
import { createClient } from 'jsr:@supabase/supabase-js@2.49.4';
import webpush from 'npm:web-push@3.6.7';
import {
  DEADLINE_PAYLOAD,
  DispatchDeps,
  dispatchDueReminders,
  DueReminder,
  secretMatches,
} from './dispatch.ts';

Deno.serve(async (req) => {
  if (req.method !== 'POST') {
    return new Response('Method not allowed', { status: 405 });
  }
  if (!secretMatches(req.headers.get('x-reminder-cron-secret'),
                     Deno.env.get('REMINDER_CRON_SECRET'))) {
    return new Response('Forbidden', { status: 403 });
  }

  const publicKey = Deno.env.get('WEB_PUSH_VAPID_PUBLIC_KEY');
  const privateKey = Deno.env.get('WEB_PUSH_VAPID_PRIVATE_KEY');
  const subject = Deno.env.get('WEB_PUSH_SUBJECT');
  if (!publicKey || !privateKey || !subject) {
    return Response.json({ error: 'web_push_not_configured' }, { status: 503 });
  }
  webpush.setVapidDetails(subject, publicKey, privateKey);

  const supabase = createClient(
    Deno.env.get('SUPABASE_URL')!,
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    { auth: { persistSession: false } },
  );

  const send: DispatchDeps['send'] = async (target, payload) => {
    const result = await webpush.sendNotification(target, payload, {
      TTL: 60 * 60,
      urgency: 'normal',
    });
    return result.statusCode;
  };
  const record: DispatchDeps['record'] = async (subscriptionId, status) => {
    const { error } = await supabase.rpc('record_push_delivery', {
      p_subscription_id: subscriptionId,
      p_http_status: status,
    });
    if (error) console.error('record_push_delivery failed', error.message);
  };
  const claimWith = (rpc: string) => async (limit: number) => {
    const { data, error } = await supabase.rpc(rpc, { p_limit: limit });
    if (error) throw error;
    return (data ?? []) as DueReminder[];
  };

  const summary = await dispatchDueReminders({
    claimDue: claimWith('claim_due_study_reminders'),
    send,
    record,
  });
  // Date reminders: a separate claim and their own neutral text. A database
  // without the function yet (older deploy) only skips this part.
  let dates = { claimed: 0, delivered: 0, failed: 0 };
  try {
    dates = await dispatchDueReminders(
      { claimDue: claimWith('claim_due_deadline_reminders'), send, record },
      200,
      DEADLINE_PAYLOAD,
    );
  } catch (error) {
    console.error('date reminders skipped', (error as Error).message ?? 'error');
  }

  // Counts only: no endpoints or user ids in logs.
  console.log('study reminders', summary, 'date reminders', dates);
  return Response.json({ ...summary, dates });
});
