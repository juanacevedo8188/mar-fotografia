-- =========================================================
-- FotoSUP — esquema completo. Correr una vez en Supabase:
-- Dashboard → SQL Editor → pegar todo → Run.
-- =========================================================
create extension if not exists pgcrypto;

-- ---------- Administradores ----------
create table if not exists admins (
  user_id uuid primary key references auth.users on delete cascade
);

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public, extensions as $$
  select exists (select 1 from admins where user_id = auth.uid())
$$;

-- ---------- Ajustes (una sola fila) ----------
create table if not exists settings (
  id int primary key default 1 check (id = 1),
  site_name text default 'M.A.R Fotografía',
  tagline text default 'Fotografía de stand up paddle y eventos',
  watermark_text text,
  alias text,
  cbu text,
  titular text,
  whatsapp text,          -- solo números, con código de país: 5493411234567
  instagram text,         -- usuario sin @
  youtube text,           -- URL del canal
  price_photo numeric not null default 0,
  pack_size int,          -- ej: 5
  pack_price numeric,     -- precio de ese pack completo
  live_active boolean not null default false,
  live_title text,
  live_url text,          -- URL de YouTube (video en vivo o canal)
  updated_at timestamptz default now()
);
-- Marca y "Quién soy" (editables desde Panel → Ajustes)
alter table settings add column if not exists color_primary text default '#0b2540';
alter table settings add column if not exists color_accent text default '#ff5a36';
alter table settings add column if not exists logo_url text;
alter table settings add column if not exists about_title text default 'Quién soy';
alter table settings add column if not exists about_photo_url text;
alter table settings add column if not exists about_tags text default 'Competencias de SUP, Eventos, Transmisiones en vivo';
alter table settings add column if not exists about_text text default
  E'Soy fotógrafo independiente. Recorro las competencias de stand up paddle para que cada remador tenga sus mejores fotos, y también cubro eventos sociales y deportivos.\n\nAdemás transmito en vivo las competencias, para que familia y amigos las sigan desde donde estén.\n\nSi querés que cubra tu evento, escribime y lo charlamos.';

-- Chat de ayuda: si queda vacío, la web usa las preguntas por defecto
alter table settings add column if not exists faq text;

-- Portada y portfolio (Panel → Ajustes → Portada / Trabajos)
alter table settings add column if not exists hero_url text;
alter table settings add column if not exists hero_title text default E'Tu remada,
en foto.';
alter table settings add column if not exists hero_caption text;
alter table settings add column if not exists portfolio text[] not null default '{}';
-- Logo que se estampa en las fotos al subirlas (opcional)
alter table settings add column if not exists stamp_url text;
alter table settings add column if not exists stamp_pos text default 'bl';
alter table settings add column if not exists stamp_size numeric default 18;
alter table settings alter column color_primary set default '#08182c';
alter table settings alter column color_accent set default '#1f7ae6';
alter table settings alter column whatsapp set default '5493416561946';
update settings set whatsapp = '5493416561946' where id = 1 and (whatsapp is null or whatsapp = '');

insert into settings (id, site_name, watermark_text, instagram)
values (1, 'M.A.R Fotografía', '@m.a.r_fotografia', 'm.a.r_fotografia')
on conflict do nothing;

-- ---------- Eventos ----------
create table if not exists events (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  kind text not null default 'competencia' check (kind in ('competencia','evento')),
  location text,
  date date,
  price_photo numeric,    -- opcional: pisa el precio general
  cover_path text,
  published boolean not null default false,
  created_at timestamptz default now()
);

-- Precios propios de cada evento (si quedan vacíos, se usan los de Ajustes).
-- pack_size = 0 significa "sin pack".
alter table events add column if not exists pack_size int;
alter table events add column if not exists pack_price numeric;

-- ---------- Fotos ----------
create table if not exists photos (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references events on delete cascade,
  thumb_path text not null,     -- bucket público "previews" (con marca de agua)
  preview_path text not null,   -- bucket público "previews" (con marca de agua)
  original_path text not null,  -- bucket PRIVADO "originals"
  file_name text,
  bibs text[] not null default '{}',  -- dorsales que aparecen en la foto
  tag text,                            -- Largada, Boya 1, Llegada, Podio...
  sort int default 0,
  taken_at timestamptz,
  created_at timestamptz default now()
);
create index if not exists photos_event_idx on photos (event_id, sort);
create index if not exists photos_bibs_idx on photos using gin (bibs);
alter table photos add column if not exists faces_indexed boolean not null default false;
alter table photos add column if not exists faces_count int;
-- Colores de tabla detectados al subir (aproximados, editables en el panel)
alter table photos add column if not exists colors text[] not null default '{}';
create index if not exists photos_colors_idx on photos using gin (colors);
-- Dorsales leídos automáticamente (true = ya se pasó el lector por esta foto)
alter table photos add column if not exists bibs_indexed boolean not null default false;
-- Colores ya calculados (el proceso de fondo de tools/indexar completa los que falten)
alter table photos add column if not exists colors_indexed boolean not null default false;

-- ---------- Caras (reconocimiento facial) ----------
-- Un descriptor de 128 números por cara detectada (modelo face-api).
-- Es un DATO BIOMÉTRICO: sin lectura pública. El público solo puede
-- usar la función match_faces, que devuelve ids de fotos, nunca vectores.
create extension if not exists vector;
create table if not exists faces (
  id bigint generated always as identity primary key,
  photo_id uuid not null references photos on delete cascade,
  event_id uuid not null references events on delete cascade,
  embedding vector(128) not null,
  box real[]                     -- x, y, ancho, alto (relativos 0–1)
);
create index if not exists faces_event_idx on faces (event_id);
create index if not exists faces_photo_idx on faces (photo_id);

-- Distancia euclídea d = ‖a − b‖₂ (operador <-> de pgvector).
-- Misma persona si d < umbral. El umbral se limita a 0,6 como máximo.
create or replace function public.match_faces(
  p_event uuid, p_query vector(128), p_threshold float default 0.55, p_limit int default 300
) returns table (photo_id uuid, distance float)
language sql stable security definer set search_path = public, extensions as $$
  select f.photo_id, min(f.embedding <-> p_query) as distance
  from faces f
  -- el público busca solo en eventos visibles; el fotógrafo (admin) también en ocultos, para probar
  join events e on e.id = f.event_id and (e.published or public.is_admin())
  where f.event_id = p_event
    and f.embedding <-> p_query < least(coalesce(p_threshold, 0.55), 0.6)
    -- ignora nucas, perfiles y caras borrosas (cerca del "centro basura")
    and f.embedding <-> '[-0.06581,0.09322,0.05670,-0.02552,-0.08577,-0.04183,-0.03945,-0.05006,0.13517,-0.04192,0.21246,-0.00816,-0.23623,-0.05373,-0.01308,0.09994,-0.13464,-0.08856,-0.13704,-0.10480,0.02387,0.02958,0.01870,0.00939,-0.12625,-0.26739,-0.06936,-0.10398,0.07366,-0.14062,0.01477,0.04737,-0.15198,-0.05036,0.00717,0.03279,-0.02276,-0.07707,0.16924,-0.02086,-0.15428,-0.02242,0.01396,0.25897,0.19352,0.01448,0.02006,-0.05752,0.08606,-0.25350,0.02464,0.16209,0.07439,0.10486,0.07286,-0.16501,0.03405,0.12145,-0.15531,0.04829,0.03893,-0.07260,-0.04809,-0.07969,0.19473,0.07354,-0.10595,-0.14447,0.13174,-0.14471,-0.03172,0.10082,-0.11542,-0.17468,-0.22831,0.07432,0.36025,0.16054,-0.18505,0.02706,-0.09853,-0.01811,0.02663,0.02255,-0.07902,-0.00988,-0.08917,0.02869,0.17925,-0.05946,0.00868,0.21072,-0.00557,-0.00961,0.01382,0.01704,-0.10194,0.02292,-0.07975,-0.00303,0.10105,-0.12938,0.02164,0.08061,-0.15857,0.15359,-0.00269,-0.00570,0.01672,-0.00562,-0.07726,-0.03517,0.20499,-0.24212,0.23367,0.19638,0.03606,0.13665,0.05538,0.11645,-0.02457,-0.01009,-0.10899,-0.06172,0.03109,-0.03645,-0.01750,0.00955]'::vector >= 0.40
  group by f.photo_id
  order by 2
  limit least(coalesce(p_limit, 300), 500)
$$;
revoke all on function public.match_faces(uuid, vector, float, int) from public;
grant execute on function public.match_faces(uuid, vector, float, int) to anon, authenticated;

-- ---------- Pedidos ----------
create table if not exists orders (
  id uuid primary key default gen_random_uuid(),
  token text unique not null default encode(gen_random_bytes(18), 'hex'),
  event_id uuid references events on delete set null,
  photo_ids uuid[] not null,
  total numeric not null,
  buyer_name text,
  buyer_phone text,
  buyer_email text,
  receipt_path text,            -- bucket PRIVADO "receipts"
  status text not null default 'pendiente' check (status in ('pendiente','aprobado','rechazado')),
  note text,
  created_at timestamptz default now(),
  approved_at timestamptz
);
create index if not exists orders_status_idx on orders (status, created_at desc);

-- ---------- Agenda de transmisiones ----------
create table if not exists live_schedule (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  starts_at timestamptz not null,
  url text
);

-- ---------- Módulos (el fotógrafo los prende o apaga en Ajustes) ----------
alter table settings add column if not exists mod_calendar boolean not null default true;
alter table settings add column if not exists mod_passes boolean not null default true;
alter table settings add column if not exists mod_chat boolean not null default true;
alter table settings add column if not exists mod_selfie boolean not null default true;
alter table settings add column if not exists mod_live boolean not null default true;
alter table settings add column if not exists mod_about boolean not null default true;

-- ---------- Pase de fechas ----------
-- Pase = (Σ precio de cada fecha) × (1 − d), d según la escala "fechas:%"
alter table settings add column if not exists pass_tiers text default '2:10, 3:15, 4:20';
alter table settings add column if not exists pass_price_default numeric default 15000;
alter table settings add column if not exists pass_max_photos int not null default 0;  -- 0 = todas
alter table settings add column if not exists pass_intro text default
  'Elegí las fechas a las que vas, pagá una sola vez y asegurate todas tus fotos. Te las mando después de cada fecha, sin que tengas que buscarlas.';
alter table settings add column if not exists pass_policy text default
  'Si en alguna fecha no salís en ninguna foto, ese monto te queda como crédito para tu próximo pase.';

alter table events add column if not exists pass_price numeric;              -- vacío = precio por defecto
alter table events add column if not exists pass_quota int;                  -- vacío = sin límite
alter table events add column if not exists pass_enabled boolean not null default true;

create table if not exists passes (
  id uuid primary key default gen_random_uuid(),
  token text unique not null default encode(gen_random_bytes(18), 'hex'),
  event_ids uuid[] not null,
  base numeric,
  discount numeric,
  total numeric not null,
  buyer_name text,
  buyer_phone text,
  buyer_email text,
  bib text,
  selfie_embedding vector(128),   -- DATO BIOMÉTRICO: solo con consentimiento; sin lectura pública
  consent boolean not null default false,
  receipt_path text,
  status text not null default 'pendiente' check (status in ('pendiente','aprobado','rechazado')),
  note text,
  created_at timestamptz default now(),
  approved_at timestamptz
);
create index if not exists passes_events_idx on passes using gin (event_ids);
alter table orders add column if not exists pass_id uuid references passes on delete set null;

-- Lugares ocupados por fecha (para mostrar el cupo sin exponer los pases)
create or replace function public.pass_counts() returns table (event_id uuid, n bigint)
language sql stable security definer set search_path = public as $$
  select e, count(*) from passes, unnest(event_ids) e
  where status in ('pendiente','aprobado') group by e
$$;
revoke all on function public.pass_counts() from public;
grant execute on function public.pass_counts() to anon, authenticated;

-- =========================================================
-- Row Level Security
-- =========================================================
alter table admins enable row level security;
alter table settings enable row level security;
alter table events enable row level security;
alter table photos enable row level security;
alter table orders enable row level security;
alter table live_schedule enable row level security;
alter table faces enable row level security;
alter table passes enable row level security;

drop policy if exists "passes admin" on passes;
create policy "passes admin" on passes for all using (is_admin()) with check (is_admin());

drop policy if exists "faces admin" on faces;
create policy "faces admin" on faces for all using (is_admin()) with check (is_admin());

drop policy if exists "admins self" on admins;
create policy "admins self" on admins for select using (user_id = auth.uid());

drop policy if exists "settings read" on settings;
create policy "settings read" on settings for select using (true);
drop policy if exists "settings admin" on settings;
create policy "settings admin" on settings for update using (is_admin()) with check (is_admin());

drop policy if exists "events read" on events;
create policy "events read" on events for select using (published or is_admin());
drop policy if exists "events admin" on events;
create policy "events admin" on events for all using (is_admin()) with check (is_admin());

drop policy if exists "photos read" on photos;
create policy "photos read" on photos for select using (
  exists (select 1 from events e where e.id = event_id and (e.published or is_admin()))
);
drop policy if exists "photos admin" on photos;
create policy "photos admin" on photos for all using (is_admin()) with check (is_admin());

-- Pedidos: el público NO accede directo. Crea/consulta vía Netlify Functions.
drop policy if exists "orders admin" on orders;
create policy "orders admin" on orders for all using (is_admin()) with check (is_admin());

drop policy if exists "schedule read" on live_schedule;
create policy "schedule read" on live_schedule for select using (true);
drop policy if exists "schedule admin" on live_schedule;
create policy "schedule admin" on live_schedule for all using (is_admin()) with check (is_admin());

-- ---------- Portfolio: fotos y videos propios (también drone) ----------
-- Fotos: image_url. Videos: video_url (YouTube, Vimeo, Instagram o un .mp4
-- subido) e image_url como portada opcional. featured = aparece en la portada.
create table if not exists portfolio (
  id uuid primary key default gen_random_uuid(),
  kind text not null default 'foto' check (kind in ('foto','video')),
  category text not null default 'competencias' check (category in ('competencias','eventos','drone')),
  title text,
  event_name text,
  place text,
  date date,
  image_url text,
  video_url text,
  featured boolean not null default true,
  sort int not null default 0,
  created_at timestamptz default now()
);
create index if not exists portfolio_order_idx on portfolio (date desc nulls last, sort);
alter table portfolio enable row level security;
drop policy if exists "portfolio read" on portfolio;
create policy "portfolio read" on portfolio for select using (true);
drop policy if exists "portfolio admin" on portfolio;
create policy "portfolio admin" on portfolio for all using (is_admin()) with check (is_admin());

-- =========================================================
-- Storage
-- =========================================================
insert into storage.buckets (id, name, public) values
  ('previews',  'previews',  true),   -- miniaturas y vistas con marca de agua
  ('originals', 'originals', false),  -- originales: solo con link firmado tras aprobar
  ('receipts',  'receipts',  false)   -- comprobantes de transferencia
on conflict (id) do nothing;

drop policy if exists "fotosup admin select" on storage.objects;
create policy "fotosup admin select" on storage.objects for select to authenticated
  using (bucket_id in ('previews','originals','receipts') and public.is_admin());
drop policy if exists "fotosup admin insert" on storage.objects;
create policy "fotosup admin insert" on storage.objects for insert to authenticated
  with check (bucket_id in ('previews','originals') and public.is_admin());
drop policy if exists "fotosup admin update" on storage.objects;
create policy "fotosup admin update" on storage.objects for update to authenticated
  using (bucket_id in ('previews','originals') and public.is_admin());
drop policy if exists "fotosup admin delete" on storage.objects;
create policy "fotosup admin delete" on storage.objects for delete to authenticated
  using (bucket_id in ('previews','originals','receipts') and public.is_admin());

-- =========================================================
-- Último paso (manual): crear el usuario del fotógrafo en
-- Authentication → Users → Add user, y después:
--   insert into admins (user_id)
--   select id from auth.users where email = 'MAIL_DEL_FOTOGRAFO';
-- =========================================================
