// Troca o code do PagBank Connect. O dono precisa de sessão aal2.
// A implementação testável está em pagbank_connect_http.ts.

import { connectDeps } from "../_shared/pagbank_account_change_live.ts";
import { handlePagbankConnect } from "../_shared/pagbank_connect_http.ts";

Deno.serve((req) => handlePagbankConnect(req, connectDeps(Deno.env)));
