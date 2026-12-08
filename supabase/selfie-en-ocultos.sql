-- Búsqueda por selfie también en eventos OCULTOS, solo para el fotógrafo.
-- Sirve para probar un evento antes de mostrarlo. El público sigue
-- buscando únicamente en eventos visibles.
-- Correr una vez en Supabase → SQL Editor (ya está incluido en schema.sql).
create or replace function public.match_faces(
  p_event uuid, p_query vector(128), p_threshold float default 0.55, p_limit int default 300
) returns table (photo_id uuid, distance float)
language sql stable security definer set search_path = public, extensions as $$
  select f.photo_id, min(f.embedding <-> p_query) as distance
  from faces f
  join events e on e.id = f.event_id and (e.published or public.is_admin())
  where f.event_id = p_event
    and f.embedding <-> p_query < least(coalesce(p_threshold, 0.55), 0.6)
  group by f.photo_id
  order by 2
  limit least(coalesce(p_limit, 300), 500)
$$;
revoke all on function public.match_faces(uuid, vector, float, int) from public;
grant execute on function public.match_faces(uuid, vector, float, int) to anon, authenticated;
