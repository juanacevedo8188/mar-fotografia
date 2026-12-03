-- Fotos de marca desde el "rejunte propio" de Mar (carpeta img/ del repo).
-- Saca las fotos de la Copa Ríos del Litoral 2024 de la portada y del portfolio:
-- esas quedan solo en la galería del evento.
-- YA APLICADO el 03.12.2026. Las fotos están subidas a Storage (previews/brand/rejunte/), así no dependen del deploy de Netlify.

begin;

update settings set
  hero_url = 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/hero.jpg',
  hero_caption = E'Regata en el río · 13.01.2024
Nikon D7100 · 92 mm
1/1000 s · f/4.5 · ISO 200',
  about_photo_url = 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/mar-retrato.jpg',
  logo_url = 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/logo-mar.png',
  portfolio = '{}'
where id = 1;

-- Portfolio anterior: las 12 de la Copa 2024 y los ejemplos (también eran fotos y videos de la Copa)
delete from portfolio
where image_url like '%/previews/brand/portfolio-copa2024-%'
   or image_url like '%/previews/portfolio/ejemplo-%';

insert into portfolio (kind, category, title, event_name, place, date, image_url, featured, sort) values
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-24', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-01.jpg', true, 1),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-02.jpg', true, 2),
  ('foto', 'competencias', null, null, null, '2024-01-13', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-03.jpg', true, 3),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-04.jpg', true, 4),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-05.jpg', true, 5),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-23', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-06.jpg', true, 6),
  ('foto', 'competencias', null, null, null, '2024-01-13', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-07.jpg', true, 7),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-08.jpg', true, 8),
  ('foto', 'competencias', null, '1ª fecha FAC', null, '2026-03-21', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-09.jpg', true, 9),
  ('foto', 'eventos', null, null, null, '2026-08-15', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-10.jpg', true, 10),
  ('foto', 'competencias', 'Triatlón', 'Panamericanos Santiago 2023', 'Chile', '2023-11-02', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-11.jpg', true, 11),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-12.jpg', true, 12),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-23', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-13.jpg', false, 13),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-27', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-14.jpg', false, 14),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-15.jpg', false, 15),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-16.jpg', false, 16),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-17.jpg', false, 17),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-18.jpg', false, 18),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-19.jpg', false, 19),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-20.jpg', false, 20),
  ('foto', 'competencias', null, null, null, '2024-01-13', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-21.jpg', false, 21),
  ('foto', 'competencias', null, null, null, '2024-01-13', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-22.jpg', false, 22),
  ('foto', 'competencias', null, null, null, '2024-01-13', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-23.jpg', false, 23),
  ('foto', 'competencias', null, '1ª fecha FAC', null, '2026-03-21', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-24.jpg', false, 24),
  ('foto', 'eventos', null, null, null, '2024-11-10', 'https://smjsvrvafwvxeqrilayq.supabase.co/storage/v1/object/public/previews/brand/rejunte/pf-25.jpg', false, 25);

commit;
