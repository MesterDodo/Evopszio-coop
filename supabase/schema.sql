create table if not exists public.coop_room_state (
  room_code text primary key check (char_length(room_code) between 1 and 16),
  ratings jsonb not null default '{}'::jsonb,
  solvers jsonb not null default '{}'::jsonb,
  locks jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.coop_room_state enable row level security;

drop policy if exists "Public co-op room state access" on public.coop_room_state;
create policy "Public co-op room state access"
  on public.coop_room_state
  for all
  to anon, authenticated
  using (true)
  with check (true);

grant select, insert, update on public.coop_room_state to anon, authenticated;

create or replace function public.merge_coop_room_state(p_room_code text, p_payload jsonb)
returns jsonb
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  v_type text := coalesce(p_payload->>'type', '');
  v_node_id text := p_payload->>'nodeId';
  v_row public.coop_room_state%rowtype;
begin
  if p_room_code is null or char_length(p_room_code) not between 1 and 16 then
    raise exception 'Invalid room code';
  end if;

  insert into public.coop_room_state (room_code)
  values (p_room_code)
  on conflict (room_code) do nothing;

  update public.coop_room_state as room
  set
    ratings = case
      when v_type = 'reset' then '{}'::jsonb
      when v_type = 'rate' and v_node_id is not null
        and p_payload->>'rate' in ('good', 'part', 'miss')
        then jsonb_set(room.ratings, array[v_node_id], to_jsonb(p_payload->>'rate'), true)
      when v_type = 'seed' then coalesce(p_payload->'ratings', '{}'::jsonb) || room.ratings
      else room.ratings
    end,
    solvers = case
      when v_type = 'reset' then '{}'::jsonb
      when v_type = 'rate' and v_node_id is not null and p_payload->>'rate' = 'good'
        then jsonb_set(room.solvers, array[v_node_id], to_jsonb(coalesce(nullif(p_payload->>'sender', ''), 'Játékos')), true)
      when v_type = 'seed' then coalesce(p_payload->'solvers', '{}'::jsonb) || room.solvers
      else room.solvers
    end,
    locks = case
      when v_type = 'reset' then '{}'::jsonb
      when v_type = 'lock' and v_node_id is not null and p_payload->'locks' ? v_node_id
        then jsonb_set(room.locks, array[v_node_id], p_payload->'locks'->v_node_id, true)
      when v_type in ('unlock', 'rate') and v_node_id is not null then room.locks - v_node_id
      when v_type = 'seed' then coalesce(p_payload->'locks', '{}'::jsonb) || room.locks
      else room.locks
    end,
    updated_at = now()
  where room.room_code = p_room_code
  returning room.* into v_row;

  return jsonb_build_object(
    'type', 'state',
    'room', v_row.room_code,
    'ratings', v_row.ratings,
    'solvers', v_row.solvers,
    'locks', v_row.locks,
    'ts', extract(epoch from v_row.updated_at) * 1000
  );
end;
$$;

grant execute on function public.merge_coop_room_state(text, jsonb) to anon, authenticated;
