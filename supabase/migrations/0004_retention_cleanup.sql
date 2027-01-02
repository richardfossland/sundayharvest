-- 0004 — automatic retention: a session is deleted 30 days after its last activity.
--
-- Applies to EVERY row in harvest.sessions, whether the host was signed in
-- (host_user_id set) or anonymous. Last activity = the newest of the session's
-- created_at and last_activity_at and the created_at of its events, players,
-- votes and work_plays.
--
-- All child tables (players, player_secrets, player_roles, votes, work_plays,
-- events) reference their parent with ON DELETE CASCADE (0001), so deleting the
-- session row removes everything, participant names included.
--
-- Runs daily via pg_cron. Without pg_cron (the throwaway test Postgres) the
-- function is still created and scheduling is skipped with a notice.
--
-- Idempotent: safe to re-apply (CI applies it twice). Re-run this file after
-- re-running 0001, which grants execute on all functions to anon/authenticated.

-- Updates of the session row itself (phase changes, leader rotation, scores)
-- leave no timestamp elsewhere, so stamp them here. No default and no backfill:
-- rows not updated since this was applied stay NULL.
alter table harvest.sessions
  add column if not exists last_activity_at timestamptz;

create or replace function harvest.touch_session_activity()
returns trigger
language plpgsql
set search_path = harvest, pg_temp
as $$
begin
  new.last_activity_at = now();
  return new;
end;
$$;

drop trigger if exists sessions_touch_activity on harvest.sessions;
create trigger sessions_touch_activity
  before update on harvest.sessions
  for each row execute function harvest.touch_session_activity();

create or replace function harvest.cleanup_old_sessions()
returns integer
language plpgsql
security definer
set search_path = harvest, pg_temp
as $$
declare
  removed integer;
begin
  -- greatest() ignores NULLs, so a session that was never updated and has no
  -- child rows uses created_at.
  delete from harvest.sessions s
  where greatest(
          s.created_at,
          s.last_activity_at,
          (select max(e.created_at) from harvest.events e where e.session_id = s.id),
          (select max(p.created_at) from harvest.players p where p.session_id = s.id),
          (select max(v.created_at) from harvest.votes v where v.session_id = s.id),
          (select max(w.created_at) from harvest.work_plays w where w.session_id = s.id)
        ) < now() - interval '30 days';
  get diagnostics removed = row_count;
  return removed;
end;
$$;

-- Only the scheduled job (and admins) may run it. 0001 grants execute on new
-- harvest functions to anon/authenticated by default, and Postgres grants it to
-- PUBLIC, so both must be revoked or the public API could call it.
revoke execute on function harvest.cleanup_old_sessions() from public, anon, authenticated;

-- Daily at 04:25 UTC. Job names are shared by the whole database.
do $$
begin
  if not exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    raise notice 'pg_cron is not available: cleanup-harvest-old-sessions was not scheduled';
    return;
  end if;

  create extension if not exists pg_cron;

  if exists (select 1 from cron.job where jobname = 'cleanup-harvest-old-sessions') then
    perform cron.unschedule('cleanup-harvest-old-sessions');
  end if;

  perform cron.schedule(
    'cleanup-harvest-old-sessions',
    '25 4 * * *',
    'select harvest.cleanup_old_sessions();'
  );
end $$;
