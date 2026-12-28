-- Coordenadas das unidades da 60 Minutos, distintas do centro da cidade.
-- supabase/migrations/20261227165000_sixty_minutes_precreate.sql

\set ON_ERROR_STOP on

do $$
begin
  if (select count(distinct (latitude, longitude))
      from public.venues
      where name like '60 Minutos %'
        and city_id = 'brasilia-df') <> 3 then
    raise exception 'as três unidades de Brasília precisam de coordenadas próprias';
  end if;
  if not exists (
    select 1 from public.venues
    where name = '60 Minutos Píer 21'
      and abs(latitude - (-15.81837)) < 0.0001
      and abs(longitude - (-47.87461)) < 0.0001
  ) then
    raise exception 'Píer 21 fora da coordenada do shopping';
  end if;
  if not exists (
    select 1 from public.venues
    where name = '60 Minutos ParkShopping'
      and abs(latitude - (-15.83340)) < 0.0001
      and abs(longitude - (-47.95487)) < 0.0001
  ) then
    raise exception 'ParkShopping fora da coordenada do shopping';
  end if;
  if not exists (
    select 1 from public.venues
    where name = '60 Minutos Taguatinga'
      and abs(latitude - (-15.84145)) < 0.0001
      and abs(longitude - (-48.04401)) < 0.0001
  ) then
    raise exception 'Taguatinga fora da coordenada do shopping';
  end if;
  if not exists (
    select 1 from public.venues
    where name = '60 Minutos Santa Úrsula'
      and abs(latitude - (-21.18246)) < 0.0001
      and abs(longitude - (-47.80819)) < 0.0001
  ) then
    raise exception 'Santa Úrsula fora da coordenada do shopping';
  end if;
end $$;
