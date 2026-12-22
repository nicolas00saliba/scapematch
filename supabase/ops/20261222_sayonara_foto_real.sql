-- Foto real da Sayonara Karen (Ninja Escape Room), enviada pelo André e
-- confirmada pelo Nícolas em 22/12/2026.
-- NÃO aplicar sem o ok do Nícolas. Este arquivo não roda sozinho.
-- Aplicar só depois de publicar o app, porque os arquivos vão no bundle.
begin;

insert into public.room_photos (room_id, storage_path, sort_order)
select r.id, 'assets/demo/parceiros/ninja/sayonara-karen.jpg', 0
from public.rooms r
where r.id = '2dc5566f-f5d8-4e5f-91e1-ec4c9a800804'
  and r.venue_id = '8e6cbbc4-ff74-4976-85b0-c684e7eb528f'
  and not exists (select 1 from public.room_photos p where p.room_id = r.id);

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/ninja-sayonara-karen-vertical.jpg'
where id = '2dc5566f-f5d8-4e5f-91e1-ec4c9a800804'
  and venue_id = '8e6cbbc4-ff74-4976-85b0-c684e7eb528f'
  and vertical_image_path is null;

commit;
