// Aviso de autenticador cadastrado. O Parceiro chama depois do código.
// Não publica sozinho. O destinatário sai da sessão, não do corpo.

import { mfaEnrolledNoticeDeps } from "../_shared/pagbank_account_change_live.ts";
import { handleMfaEnrolledNotice } from "../_shared/mfa_enrolled_notice_http.ts";

Deno.serve((req) =>
  handleMfaEnrolledNotice(req, mfaEnrolledNoticeDeps(Deno.env))
);
