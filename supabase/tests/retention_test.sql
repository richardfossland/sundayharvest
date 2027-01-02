\set ON_ERROR_STOP on
set search_path = harvest, public;

create or replace function pg_temp.assert_true(cond bool, label text) returns void language plpgsql as $$
begin
  if not coalesce(cond, false) then raise exception 'FAIL [%]: expected true', label; end if;
  raise notice 'PASS [%]', label;
end $$;

-- A session created p_age ago.
create or replace function pg_temp.mksession(p_code text, p_age interval, p_owner uuid default null)
returns uuid language sql as $$
  insert into harvest.sessions(code, host_id, host_user_id, created_at)
  values (p_code, 'h', p_owner, now() - p_age) returning id;
$$;

do $$
declare
  old_full uuid; old_owned uuid; old_empty uuid; fresh uuid;
  by_event uuid; by_player uuid; by_vote uuid; by_play uuid;
  by_update uuid; stale_update uuid;
  pid uuid; removed int;
  old_age constant interval := interval '31 days';
begin
  -- Start from a known state: nothing else in the database is due.
  perform harvest.cleanup_old_sessions();

  -- Old session with old rows in every child table.
  old_full := pg_temp.mksession('RAAA', old_age);
  insert into players(session_id, name, seat, created_at)
    values (old_full, 'Kari', 0, now() - old_age) returning id into pid;
  insert into player_secrets(player_id) values (pid);
  insert into player_roles(player_id, session_id, role, team) values (pid, old_full, 'disciple', 'faithful');
  insert into votes(session_id, work, attempt, player_id, value, created_at)
    values (old_full, 1, 1, pid, 'approve', now() - old_age);
  insert into work_plays(session_id, work, player_id, card, created_at)
    values (old_full, 1, pid, 'fruit', now() - old_age);
  insert into events(session_id, type, created_at) values (old_full, 'x', now() - old_age);

  old_owned := pg_temp.mksession('RBBB', old_age, gen_random_uuid());
  old_empty := pg_temp.mksession('RCCC', old_age);
  fresh     := pg_temp.mksession('RDDD', interval '29 days');

  -- Old sessions kept alive by one recent child each.
  by_event := pg_temp.mksession('REEE', old_age);
  insert into events(session_id, type) values (by_event, 'x');

  by_player := pg_temp.mksession('RFFF', old_age);
  insert into players(session_id, name, seat) values (by_player, 'Ola', 0);

  by_vote := pg_temp.mksession('RGGG', old_age);
  insert into players(session_id, name, seat, created_at)
    values (by_vote, 'Per', 0, now() - old_age) returning id into pid;
  insert into votes(session_id, work, attempt, player_id, value) values (by_vote, 1, 1, pid, 'reject');

  by_play := pg_temp.mksession('RHHH', old_age);
  insert into players(session_id, name, seat, created_at)
    values (by_play, 'Liv', 0, now() - old_age) returning id into pid;
  insert into work_plays(session_id, work, player_id, card) values (by_play, 1, pid, 'fruit');

  -- Created long ago, no child rows, but the session row was updated just now.
  by_update := pg_temp.mksession('RIII', interval '40 days');
  update sessions set phase = 'role_reveal' where id = by_update;

  -- Updated, but too long ago. Set on insert: the trigger overwrites it on update.
  insert into sessions(code, host_id, created_at, last_activity_at)
    values ('RJJJ', 'h', now() - interval '40 days', now() - old_age)
    returning id into stale_update;

  removed := harvest.cleanup_old_sessions();
  perform pg_temp.assert_true(removed = 4, 'R: returns number of sessions deleted');

  perform pg_temp.assert_true(not exists(select 1 from sessions where id = old_full), 'R: old session deleted');
  perform pg_temp.assert_true(not exists(select 1 from sessions where id = old_owned), 'R: old owned session deleted');
  perform pg_temp.assert_true(not exists(select 1 from sessions where id = old_empty), 'R: old empty session deleted');
  perform pg_temp.assert_true(not exists(select 1 from sessions where id = stale_update), 'R: old update deleted');
  perform pg_temp.assert_true(exists(select 1 from sessions where id = by_update), 'R: recent update keeps session');
  perform pg_temp.assert_true(
    not exists(select 1 from players where session_id = old_full)
    and not exists(select 1 from player_roles where session_id = old_full)
    and not exists(select 1 from votes where session_id = old_full)
    and not exists(select 1 from work_plays where session_id = old_full)
    and not exists(select 1 from events where session_id = old_full),
    'R: children deleted');
  perform pg_temp.assert_true(
    not exists(select 1 from player_secrets s where not exists (select 1 from players p where p.id = s.player_id)),
    'R: player secrets deleted');

  perform pg_temp.assert_true(exists(select 1 from sessions where id = fresh), 'R: 29-day-old session kept');
  perform pg_temp.assert_true(exists(select 1 from sessions where id = by_event), 'R: recent event keeps session');
  perform pg_temp.assert_true(exists(select 1 from sessions where id = by_player), 'R: recent player keeps session');
  perform pg_temp.assert_true(exists(select 1 from sessions where id = by_vote), 'R: recent vote keeps session');
  perform pg_temp.assert_true(exists(select 1 from sessions where id = by_play), 'R: recent work play keeps session');

  perform pg_temp.assert_true(
    not has_function_privilege('anon', 'harvest.cleanup_old_sessions()', 'execute'), 'R: anon cannot execute');
  perform pg_temp.assert_true(
    not has_function_privilege('authenticated', 'harvest.cleanup_old_sessions()', 'execute'),
    'R: authenticated cannot execute');
end $$;

select 'ALL RETENTION TESTS PASSED' as result;
