// Não cria subconta. Devolve o link do PagBank Connect.
// O dono precisa do autenticador. A implementação testável está em
// pagbank_provision_http.ts.

import { provisionDeps } from "../_shared/pagbank_account_change_live.ts";
import { handleProvisionVenueWallet } from "../_shared/pagbank_provision_http.ts";

Deno.serve((req) => handleProvisionVenueWallet(req, provisionDeps(Deno.env)));
