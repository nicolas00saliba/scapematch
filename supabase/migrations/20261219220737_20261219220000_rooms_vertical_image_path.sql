-- Arte vertical 9:16 do card de grupo. Mesmo formato de
-- room_photos.storage_path: caminho assets/... no app, ou
-- <venue_id>/<room_id>/vertical.jpg no bucket privado room-photos.
-- Nulo: o card cai na foto padrão da sala.
--
-- public.rooms continua pública para SELECT (anon, authenticated e
-- bot_readonly). Esta migration só acrescenta coluna; não cria tabela
-- restrita e não mexe em GRANT/RLS.
--
-- groups_with_counts lê public.groups, não as colunas da sala. O app
-- busca a sala em public.rooms e passa a pedir vertical_image_path.

alter table public.rooms
  add column if not exists vertical_image_path text;

comment on column public.rooms.vertical_image_path is
  'Arte vertical 9:16 do card de grupo. Caminho assets/... ou <venue_id>/<room_id>/vertical.jpg no bucket room-photos. Nulo usa a foto padrão da sala.';

-- Salas cuja foto oficial já é um asset local. Idempotente: pode rodar de novo.
update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/elementar-a-selecao-vertical.jpg'
where id = 'e7bbecd0-6ee1-4cad-950e-f9bdf3357204';

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/elementar-projeto-arquivado-vertical.jpg'
where id = '859ad425-d459-4192-b92c-6f3919d78074';

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/escapemaster-boate-319-vertical.jpg'
where id in (
  '4b7e4346-0dc0-40be-9840-37a178f44543',
  '8ac02da9-9db3-42b1-8c38-603490e0dfdd'
);

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/escapemaster-operacao-volaris-vertical.jpg'
where id in (
  'e05a307b-7aaa-4133-a07a-beef17e97071',
  'f7e828c3-9055-4b4e-bc55-0bb0857cd01d'
);

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/fabrica-crime-no-sertao-vertical.jpg'
where id = '1943faf1-9dab-480e-9ce5-93173e619d94';

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/fabrica-projeto-vector-vertical.jpg'
where id = '6ecf4041-1c03-413b-92df-4811481dbe67';

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/minos-freak-circus-vertical.jpg'
where id = '8a5b6de2-c4d2-46d8-88b0-b259f32adc43';

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/minos-o-retorno-de-billy-vertical.jpg'
where id = '9c411d09-a028-49c0-b22d-ce81d0f65a20';

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/minos-viagem-ao-quarto-de-andy-vertical.jpg'
where id = 'd9d6121b-1a27-4334-848e-1d64759905c6';

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/ninja-incriminados-pela-yakuza-vertical.jpg'
where id = '1e2bd246-16ab-4711-b1ee-96b11527d607';

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/puzzle-acerto-de-contas-vertical.jpg'
where id = 'd212d899-17b1-42a5-a6ba-ea259de16396';

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/puzzle-hacker-vertical.jpg'
where id = '03c1fded-7127-491f-b39f-24a8ffca4e77';

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/puzzle-o-colecionador-vertical.jpg'
where id = '5f1c1440-4e01-4f85-affa-7fd1f8d2aabb';

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/puzzle-operacao-russia-logo-vertical.jpg'
where id = '62d7655c-f0d0-46f7-a4f5-c93ea1eab6ea';

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/synapse-logo-vertical.jpg'
where id in (
  '21f32163-50ad-4892-883c-e10af36fb7cc',
  '3778d576-b19b-4567-bcba-7031ba1718a6',
  'e5aadc15-a0ae-41a7-b48e-b729f93369ac'
);

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/synapse-gama-lab-vertical.jpg'
where id = 'f977b942-c89f-4045-81bc-9b2244cf0885';

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/synapse-m4tr1x-vertical.jpg'
where id = '33574f8b-7ef1-47b3-8915-a7ae72cac67d';

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/synapse-teerrifier-vertical.jpg'
where id = '1d41df92-e7e2-4c11-9fb5-e8bb2c92a086';

-- Missão Ninja (c2426677-a816-4c92-a12d-3a5626823e2d) usa o bucket room-photos,
-- não um asset local. Depois do merge:
-- 1. Enviar o arquivo aprovado (720×1280) para
--    8e6cbbc4-ff74-4976-85b0-c684e7eb528f/c2426677-a816-4c92-a12d-3a5626823e2d/vertical.jpg
-- 2. Gravar esse caminho em public.rooms.vertical_image_path.
-- A migration não faz o upload nem aponta a coluna para um objeto que ainda
-- não está no bucket.
--
-- Sem arte vertical (seguem com a foto padrão, ou sem foto):
--   Sala Teste Pagamento Real, Sala Teste — O Enigma, Sayonara Karen.
