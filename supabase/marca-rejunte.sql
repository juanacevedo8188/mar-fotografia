-- Fotos de marca desde el "rejunte propio" de Mar (carpeta img/ del repo).
-- Saca las fotos de la Copa Ríos del Litoral 2024 de la portada y del portfolio:
-- esas quedan solo en la galería del evento.
-- Correr una vez en Supabase → SQL Editor, después de publicar el sitio con la carpeta img/.

begin;

update settings set
  hero_url = 'img/hero.jpg',
  hero_caption = E'Regata en el río · 13.01.2024
Nikon D7100 · 92 mm
1/1000 s · f/4.5 · ISO 200',
  about_photo_url = 'img/mar-retrato.jpg',
  logo_url = 'img/logo-mar.png',
  portfolio = '{}'
where id = 1;

-- Portfolio anterior: las 12 de la Copa 2024 y los ejemplos (también eran fotos y videos de la Copa)
delete from portfolio
where image_url like '%/previews/brand/portfolio-copa2024-%'
   or image_url like '%/previews/portfolio/ejemplo-%';

insert into portfolio (kind, category, title, event_name, place, date, image_url, featured, sort) values
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-24', 'img/pf/01.jpg', true, 1),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'img/pf/02.jpg', true, 2),
  ('foto', 'competencias', null, null, null, '2024-01-13', 'img/pf/03.jpg', true, 3),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'img/pf/04.jpg', true, 4),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'img/pf/05.jpg', true, 5),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-23', 'img/pf/06.jpg', true, 6),
  ('foto', 'competencias', null, null, null, '2024-01-13', 'img/pf/07.jpg', true, 7),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'img/pf/08.jpg', true, 8),
  ('foto', 'competencias', null, '1ª fecha FAC', null, '2026-03-21', 'img/pf/09.jpg', true, 9),
  ('foto', 'eventos', null, null, null, '2026-08-15', 'img/pf/10.jpg', true, 10),
  ('foto', 'competencias', 'Triatlón', 'Panamericanos Santiago 2023', 'Chile', '2023-11-02', 'img/pf/11.jpg', true, 11),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'img/pf/12.jpg', true, 12),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-23', 'img/pf/13.jpg', false, 13),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-27', 'img/pf/14.jpg', false, 14),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'img/pf/15.jpg', false, 15),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'img/pf/16.jpg', false, 16),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'img/pf/17.jpg', false, 17),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'img/pf/18.jpg', false, 18),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'img/pf/19.jpg', false, 19),
  ('foto', 'competencias', null, 'Panamericanos Santiago 2023', 'Chile', '2023-10-30', 'img/pf/20.jpg', false, 20),
  ('foto', 'competencias', null, null, null, '2024-01-13', 'img/pf/21.jpg', false, 21),
  ('foto', 'competencias', null, null, null, '2024-01-13', 'img/pf/22.jpg', false, 22),
  ('foto', 'competencias', null, null, null, '2024-01-13', 'img/pf/23.jpg', false, 23),
  ('foto', 'competencias', null, '1ª fecha FAC', null, '2026-03-21', 'img/pf/24.jpg', false, 24),
  ('foto', 'eventos', null, null, null, '2024-11-10', 'img/pf/25.jpg', false, 25);

commit;
