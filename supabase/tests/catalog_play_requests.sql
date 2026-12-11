-- Um pedido por usuário. A lista pública não traz quem pediu.
-- Casa parceira não entra na lista da cidade.

\set ON_ERROR_STOP on

insert into auth.users (id, email, raw_user_meta_data)
values (
  'ca111111-1111-4111-8111-111111111111',
  'pedido-um@example.com',
  '{"display_name":"Pedido Um"}'
), (
  'ca222222-2222-4222-8222-222222222222',
  'pedido-dois@example.com',
  '{"display_name":"Pedido Dois"}'
)
on conflict (id) do nothing;

insert into public.admins (user_id)
values ('ca111111-1111-4111-8111-111111111111')
on conflict (user_id) do nothing;

insert into public.venue_catalog (
  id, name, city_name, state_code, city_id, address, website, instagram,
  source, source_url, name_normalized, city_normalized, is_partner
) values (
  'ca311111-1111-4111-8111-111111111111',
  'Casa Fora',
  'Curitiba',
  'PR',
  'curitiba',
  'Rua Publica 10',
  'https://example.com/casa-fora',
  '',
  'teste',
  'https://example.com/fonte',
  'casa fora',
  'curitiba',
  false
), (
  'ca411111-1111-4111-8111-111111111111',
  'Casa Ja Parceira',
  'Curitiba',
  'PR',
  'curitiba',
  '',
  '',
  '',
  'teste',
  'https://example.com/fonte-2',
  'casa ja parceira',
  'curitiba',
  true
);

begin;
select set_config('request.jwt.claim.sub', 'ca111111-1111-4111-8111-111111111111', true);
select public.request_catalog_play('ca311111-1111-4111-8111-111111111111');
select public.request_catalog_play('ca311111-1111-4111-8111-111111111111');
select set_config('request.jwt.claim.sub', 'ca222222-2222-4222-8222-222222222222', true);
select public.request_catalog_play('ca311111-1111-4111-8111-111111111111');
commit;

do $$
declare
  v_count bigint;
  v_row jsonb;
  v_board text;
begin
  select interest_count into v_count
  from public.list_unclaimed_catalog('curitiba')
  where id = 'ca311111-1111-4111-8111-111111111111';
  if v_count <> 2 then
    raise exception 'contagem publica deveria ser 2, veio %', v_count;
  end if;
  if exists (
    select 1 from public.list_unclaimed_catalog('curitiba')
    where id = 'ca411111-1111-4111-8111-111111111111'
  ) then
    raise exception 'parceira apareceu entre as outras casas';
  end if;
  select to_jsonb(row) into v_row
  from public.list_unclaimed_catalog('curitiba') row
  where id = 'ca311111-1111-4111-8111-111111111111';
  if v_row::text like '%user_id%' or v_row::text like '%pedido-um%' then
    raise exception 'a lista publica expoe quem pediu: %', v_row;
  end if;
end $$;

begin;
select set_config('request.jwt.claim.sub', 'ca111111-1111-4111-8111-111111111111', true);
select set_config('request.jwt.claim.aal', 'aal2', true);
do $$
declare
  v_board text;
begin
  v_board := public.admin_catalog_play_requests()::text;
  if v_board like '%user_id%' or v_board like '%pedido-um%' then
    raise exception 'a fila do admin expoe quem pediu: %', v_board;
  end if;
  if v_board not like '%Casa Fora%' then
    raise exception 'a fila do admin nao trouxe a casa: %', v_board;
  end if;
end $$;
commit;

begin;
select set_config('request.jwt.claim.sub', 'ca222222-2222-4222-8222-222222222222', true);
do $$
begin
  begin
    perform public.request_catalog_play('ca411111-1111-4111-8111-111111111111');
    raise exception 'parceira aceitou pedido';
  exception
    when sqlstate 'P0002' then
      null;
  end;
end $$;
rollback;

select set_config('request.jwt.claim.sub', '', false);
do $$
begin
  begin
    perform public.request_catalog_play('ca311111-1111-4111-8111-111111111111');
    raise exception 'visitante registrou pedido';
  exception
    when sqlstate '28000' then
      null;
  end;
end $$;
