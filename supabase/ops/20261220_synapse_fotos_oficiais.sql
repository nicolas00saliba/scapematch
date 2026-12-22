-- Fotos oficiais da Synapse enviadas pelo Edson em 20/12/2026.
-- NÃO aplicar sem o ok do Nícolas. Este arquivo não roda sozinho.
--
-- A capa da casa e as fotos de Gama Lab, M4tr1x e Teerrifier ficam no
-- mesmo caminho do bundle. Publicar o app troca o arquivo.
-- Box Relíquias do Infinito, Experimento e Sequestro ainda apontam para
-- o logo da casa. Depois do merge, gravar o banner oficial:

update public.room_photos
set storage_path = 'assets/demo/parceiros/synapse/box-reliquias-do-infinito.jpg'
where room_id = '21f32163-50ad-4892-883c-e10af36fb7cc'
  and storage_path = 'assets/demo/parceiros/synapse/logo.png';

update public.room_photos
set storage_path = 'assets/demo/parceiros/synapse/experimento.jpg'
where room_id = '3778d576-b19b-4567-bcba-7031ba1718a6'
  and storage_path = 'assets/demo/parceiros/synapse/logo.png';

update public.room_photos
set storage_path = 'assets/demo/parceiros/synapse/sequestro.jpg'
where room_id = 'e5aadc15-a0ae-41a7-b48e-b729f93369ac'
  and storage_path = 'assets/demo/parceiros/synapse/logo.png';

-- As verticais continuam as atuais: os banners são horizontais e o
-- letreiro não cabe numa faixa 9:16 sem corte, redução ou barra.
-- synapse-logo-vertical.jpg, synapse-gama-lab-vertical.jpg,
-- synapse-m4tr1x-vertical.jpg, synapse-teerrifier-vertical.jpg.
