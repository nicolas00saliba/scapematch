-- Lista pública de avaliações da sala, com ou sem comentário.
-- A média continua em room_rating. Esta função só devolve o que já é
-- visível: flag ligada, sala de casa aprovada, avaliação não oculta.
-- Não aplicada em produção por este PR.

create or replace function public.room_public_reviews(
  p_room_id uuid,
  p_limit integer default 20,
  p_offset integer default 0
)
returns table (
  id uuid,
  first_name text,
  comment text,
  overall numeric,
  created_at timestamptz,
  reply text,
  reply_at timestamptz,
  total_count bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if p_limit is null or p_limit < 1 or p_limit > 50
    or p_offset is null or p_offset < 0
  then
    raise exception 'página inválida' using errcode = '22023';
  end if;

  return query
  select
    review.id,
    pg_catalog.split_part(profile.display_name, ' ', 1),
    review.comment,
    review.overall,
    review.created_at,
    reply.body,
    reply.created_at,
    count(*) over ()
  from public.room_reviews review
  join public.profiles profile on profile.id = review.author_id
  join public.rooms room on room.id = review.room_id
  join public.venues venue on venue.id = room.venue_id
  left join public.review_replies reply on reply.review_id = review.id
  where private.reviews_enabled()
    and review.room_id = p_room_id
    and review.hidden_at is null
    and venue.status = 'approved'
    and venue.suspended_at is null
  order by review.created_at desc, review.id
  limit p_limit
  offset p_offset;
end;
$$;

comment on function public.room_public_reviews(uuid, integer, integer) is
  'Avaliação visível com o primeiro nome e a nota geral, mesmo sem comentário. Página de até 50. Sem nota por categoria e sem o id de quem avaliou.';

revoke all on function public.room_public_reviews(uuid, integer, integer)
  from public, anon, authenticated, service_role;
grant execute on function public.room_public_reviews(uuid, integer, integer)
  to anon, authenticated;
