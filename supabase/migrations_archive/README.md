# Fora do caminho de migration

Estes quatro arquivos estavam em `supabase/migrations` com versões que não existem em `supabase_migrations.schema_migrations` do projeto `eujlhicairvksvmssruz`. Não rodaram em produção.

O SQL que rodou em 11/12/2026 está nas versões `20261211150332` a `20261211150658`. Um banco criado do zero aplica esses arquivos. Estes quatro ficam aqui para não serem aplicados de novo por cima do que já está em produção.

- `20261211180000_venue_catalog.sql`
- `20261211180100_venue_catalog_rows.sql` — carga nacional do catálogo, gerada por `tools/collect_escape_catalog.py`
- `20261211180200_venue_catalog_link.sql` — o próprio arquivo diz que não entra em produção
- `20261211180300_partner_review_guard.sql`

Não fazem parte de `db push`. Não aplicar no remoto.
