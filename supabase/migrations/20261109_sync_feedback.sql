-- Atomic music feedback replacement with newest-wins, and newest-wins on focus sessions.
create trigger focus_sessions_guard before update on public.focus_sessions for each row execute function public.fb_guard_update();

create or replace function public.sync_feedback(p jsonb)
returns text language plpgsql security invoker set search_path = public as $$
declare
  inc timestamptz := coalesce((p->>'updated_at')::timestamptz, now());
  cur timestamptz;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  select max(updated_at) into cur from music_feedback where user_id = auth.uid();
  if cur is not null and cur > inc then return 'stale'; end if;
  delete from music_feedback where user_id = auth.uid();
  insert into music_feedback (user_id, track_id, kind, updated_at)
    select auth.uid(), x, 'like', inc from jsonb_array_elements_text(coalesce(p->'likes','[]'::jsonb)) x
    union all
    select auth.uid(), x, 'dislike', inc from jsonb_array_elements_text(coalesce(p->'dislikes','[]'::jsonb)) x
  on conflict (user_id, track_id) do nothing;
  return 'ok';
end $$;
revoke all on function public.sync_feedback(jsonb) from public, anon;
grant execute on function public.sync_feedback(jsonb) to authenticated;
