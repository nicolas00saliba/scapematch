// Desconecta a conta PagBank da casa. Dono com autenticador fresco ou
// Admin com MFA. A implementação testável está em pagbank_disconnect_http.ts.

import { disconnectDeps } from "../_shared/pagbank_account_change_live.ts";
import { handlePagbankDisconnect } from "../_shared/pagbank_disconnect_http.ts";

Deno.serve((req) => handlePagbankDisconnect(req, disconnectDeps(Deno.env)));
