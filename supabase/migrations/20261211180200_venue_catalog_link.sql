-- Liga a ficha pública à parceira da mesma cidade.
-- "puzzle" encontra "puzzle game" (Puzzle Room e Puzzle Room Escape Game).
-- Não aplica em produção neste PR.

update public.venue_catalog as catalog
set
  is_partner = true,
  venue_id = venue.id
from public.venues as venue
where catalog.venue_id is null
  and venue.is_partner
  and venue.city_id = catalog.city_id
  and venue.status not in ('rejected', 'merged')
  and (
    catalog.name_normalized = venue.name_normalized
    or (
      char_length(catalog.name_normalized) >= 4
      and venue.name_normalized like catalog.name_normalized || '%'
    )
    or (
      char_length(venue.name_normalized) >= 4
      and catalog.name_normalized like venue.name_normalized || '%'
    )
  );
