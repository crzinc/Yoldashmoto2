-- Housekeeping every 5 minutes: expire SOS signals older than 6 h, turn
-- unanswered mechanic searches into "no mechanic" after 15 min, and take
-- silent mechanics offline. Safe to run again (re-schedules the same job).
create extension if not exists pg_cron;

select cron.unschedule(jobid) from cron.job where jobname = 'ym-expire';
select cron.schedule('ym-expire', '*/5 * * * *', 'select public.expire_stale()');

select jobname, schedule, command, active from cron.job where jobname = 'ym-expire';
