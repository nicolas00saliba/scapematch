-- Fotos reais da Ninja Escape Room (André), conferidas pelo Nícolas em 22/12/2026.
-- Só roda depois da publicação do app, porque os arquivos entram no bundle.
-- NÃO aplicar sem o ok do Nícolas. Este arquivo não roda sozinho.
-- Transação única, idempotente, com trava pelo valor atual de cada sala.
--
-- room_photos não tem UNIQUE em sort_order. O app mostra uma foto por posição
-- (a mais recente). Por isso a foto antiga sai da posição 0 antes de entrar a
-- do André: senão a antiga some da vitrine. Limite de exibição: 6 fotos.
-- Não há trigger em room_photos.
--
-- venue_id 8e6cbbc4-ff74-4976-85b0-c684e7eb528f

begin;

-- Sayonara Karen, sala 2dc5566f-f5d8-4e5f-91e1-ec4c9a800804:
-- sem linhas em room_photos e vertical_image_path nulo.
insert into public.room_photos (room_id, storage_path, sort_order)
select
  r.id,
  'assets/demo/parceiros/verticais/ninja-sayonara-karen-vertical.jpg',
  0
from public.rooms r
where r.id = '2dc5566f-f5d8-4e5f-91e1-ec4c9a800804'
  and r.venue_id = '8e6cbbc4-ff74-4976-85b0-c684e7eb528f'
  and not exists (
    select 1 from public.room_photos p where p.room_id = r.id
  );

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/ninja-sayonara-karen-vertical.jpg'
where id = '2dc5566f-f5d8-4e5f-91e1-ec4c9a800804'
  and venue_id = '8e6cbbc4-ff74-4976-85b0-c684e7eb528f'
  and vertical_image_path is null;

-- Incriminados pela Yakuza, sala 1e2bd246-16ab-4711-b1ee-96b11527d607.
-- room_photos 87bc9403-7dee-48c0-bc73-88e530260ad4 está em
-- assets/demo/parceiros/ninja/yakuza.jpg, sort_order 0.
update public.room_photos p
set sort_order = 1
where p.id = '87bc9403-7dee-48c0-bc73-88e530260ad4'
  and p.room_id = '1e2bd246-16ab-4711-b1ee-96b11527d607'
  and p.storage_path = 'assets/demo/parceiros/ninja/yakuza.jpg'
  and p.sort_order = 0
  and exists (
    select 1
    from public.rooms r
    where r.id = p.room_id
      and r.venue_id = '8e6cbbc4-ff74-4976-85b0-c684e7eb528f'
  )
  and not exists (
    select 1
    from public.room_photos other
    where other.room_id = p.room_id
      and other.storage_path =
        'assets/demo/parceiros/verticais/ninja-incriminados-pela-yakuza-vertical.jpg'
  );

insert into public.room_photos (room_id, storage_path, sort_order)
select
  r.id,
  'assets/demo/parceiros/verticais/ninja-incriminados-pela-yakuza-vertical.jpg',
  0
from public.rooms r
where r.id = '1e2bd246-16ab-4711-b1ee-96b11527d607'
  and r.venue_id = '8e6cbbc4-ff74-4976-85b0-c684e7eb528f'
  and exists (
    select 1
    from public.room_photos p
    where p.id = '87bc9403-7dee-48c0-bc73-88e530260ad4'
      and p.room_id = r.id
      and p.storage_path = 'assets/demo/parceiros/ninja/yakuza.jpg'
      and p.sort_order = 1
  )
  and not exists (
    select 1
    from public.room_photos p
    where p.room_id = r.id
      and p.storage_path =
        'assets/demo/parceiros/verticais/ninja-incriminados-pela-yakuza-vertical.jpg'
  );

-- Missão Ninja, sala c2426677-a816-4c92-a12d-3a5626823e2d.
-- room_photos a6fe06dc-4af8-4599-95fb-f845ae6ee0c4 está em
-- 8e6cbbc4-ff74-4976-85b0-c684e7eb528f/c2426677-a816-4c92-a12d-3a5626823e2d/pic-1796764145518000-0.jpg
-- sort_order 0. A foto antiga fica em segundo lugar.
update public.room_photos p
set sort_order = 1
where p.id = 'a6fe06dc-4af8-4599-95fb-f845ae6ee0c4'
  and p.room_id = 'c2426677-a816-4c92-a12d-3a5626823e2d'
  and p.storage_path =
    '8e6cbbc4-ff74-4976-85b0-c684e7eb528f/c2426677-a816-4c92-a12d-3a5626823e2d/pic-1796764145518000-0.jpg'
  and p.sort_order = 0
  and exists (
    select 1
    from public.rooms r
    where r.id = p.room_id
      and r.venue_id = '8e6cbbc4-ff74-4976-85b0-c684e7eb528f'
  )
  and not exists (
    select 1
    from public.room_photos other
    where other.room_id = p.room_id
      and other.storage_path =
        'assets/demo/parceiros/verticais/ninja-missao-ninja-vertical.jpg'
  );

insert into public.room_photos (room_id, storage_path, sort_order)
select
  r.id,
  'assets/demo/parceiros/verticais/ninja-missao-ninja-vertical.jpg',
  0
from public.rooms r
where r.id = 'c2426677-a816-4c92-a12d-3a5626823e2d'
  and r.venue_id = '8e6cbbc4-ff74-4976-85b0-c684e7eb528f'
  and exists (
    select 1
    from public.room_photos p
    where p.id = 'a6fe06dc-4af8-4599-95fb-f845ae6ee0c4'
      and p.room_id = r.id
      and p.storage_path =
        '8e6cbbc4-ff74-4976-85b0-c684e7eb528f/c2426677-a816-4c92-a12d-3a5626823e2d/pic-1796764145518000-0.jpg'
      and p.sort_order = 1
  )
  and not exists (
    select 1
    from public.room_photos p
    where p.room_id = r.id
      and p.storage_path =
        'assets/demo/parceiros/verticais/ninja-missao-ninja-vertical.jpg'
  );

commit;

-- Desfazer, só com o ok do Nícolas, depois de conferir o estado atual:
-- begin;
-- delete from public.room_photos
-- where room_id = '2dc5566f-f5d8-4e5f-91e1-ec4c9a800804'
--   and storage_path = 'assets/demo/parceiros/verticais/ninja-sayonara-karen-vertical.jpg'
--   and sort_order = 0;
-- update public.rooms
-- set vertical_image_path = null
-- where id = '2dc5566f-f5d8-4e5f-91e1-ec4c9a800804'
--   and venue_id = '8e6cbbc4-ff74-4976-85b0-c684e7eb528f'
--   and vertical_image_path = 'assets/demo/parceiros/verticais/ninja-sayonara-karen-vertical.jpg';
-- delete from public.room_photos
-- where room_id = '1e2bd246-16ab-4711-b1ee-96b11527d607'
--   and storage_path = 'assets/demo/parceiros/verticais/ninja-incriminados-pela-yakuza-vertical.jpg'
--   and sort_order = 0;
-- update public.room_photos
-- set sort_order = 0
-- where id = '87bc9403-7dee-48c0-bc73-88e530260ad4'
--   and room_id = '1e2bd246-16ab-4711-b1ee-96b11527d607'
--   and storage_path = 'assets/demo/parceiros/ninja/yakuza.jpg'
--   and sort_order = 1;
-- delete from public.room_photos
-- where room_id = 'c2426677-a816-4c92-a12d-3a5626823e2d'
--   and storage_path = 'assets/demo/parceiros/verticais/ninja-missao-ninja-vertical.jpg'
--   and sort_order = 0;
-- update public.room_photos
-- set sort_order = 0
-- where id = 'a6fe06dc-4af8-4599-95fb-f845ae6ee0c4'
--   and room_id = 'c2426677-a816-4c92-a12d-3a5626823e2d'
--   and storage_path = '8e6cbbc4-ff74-4976-85b0-c684e7eb528f/c2426677-a816-4c92-a12d-3a5626823e2d/pic-1796764145518000-0.jpg'
--   and sort_order = 1;
-- commit;
