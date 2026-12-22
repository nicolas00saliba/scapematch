-- Fotos reais da Ninja Escape Room enviadas pelo André em 21/12/2026.
-- NÃO aplicar sem o ok do Nícolas. Este arquivo não roda sozinho.
--
-- A capa da casa (assets/images/venues/ninja-cover.jpg) e a vertical de
-- Incriminados pela Yakuza (assets/demo/parceiros/verticais/
-- ninja-incriminados-pela-yakuza-vertical.jpg) ficam no mesmo caminho do
-- bundle. Publicar o app troca o arquivo.
--
-- A vertical da Missão Ninja hoje aponta para o Storage
-- (8e6cbbc4-.../c2426677-.../vertical.jpg), que guarda a arte gerada.
-- Depois do merge e da publicação, apontar para a foto real no bundle:

update public.rooms
set vertical_image_path = 'assets/demo/parceiros/verticais/ninja-missao-ninja-vertical.jpg'
where id = 'c2426677-a816-4c92-a12d-3a5626823e2d'
  and venue_id = '8e6cbbc4-ff74-4976-85b0-c684e7eb528f'
  and vertical_image_path = '8e6cbbc4-ff74-4976-85b0-c684e7eb528f/c2426677-a816-4c92-a12d-3a5626823e2d/vertical.jpg';

-- Sayonara, Karen... continua sem foto própria (hoje mostra o logo).
-- A quinta foto enviada pelo André (sala com TV antiga, mesa e mural de
-- fotos, luz amarela) ainda não foi confirmada como sendo essa sala.
