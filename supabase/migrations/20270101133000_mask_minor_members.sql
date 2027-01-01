-- Menores de idade não aparecem por inteiro para quem não é do grupo.
--
-- group_members_public é SECURITY DEFINER e o anon executa. Ela devolvia
-- nome e foto de todos os membros de grupos de casas visíveis, sem olhar a
-- idade. Desde o #408 a conta vale a partir de 13 anos, então jogadores de
-- 13 a 17 anos apareciam para qualquer visitante (LGPD art. 14 e ECA).
--
-- Regra desta migration, igual nas três funções:
-- * Nome completo e foto só saem quando o membro é adulto
--   (private.is_adult(birth_date)) ou quando quem chama tem vínculo:
--   o próprio membro, membro do mesmo grupo, criador do grupo, dono da
--   casa ou admin em aal2 (nas listas de amigos e turmas, a amizade
--   aceita ou a turma aceita pelos dois fazem esse papel).
-- * birth_date nula conta como menor enquanto a data não for informada.
--   Convidado sem conta (user_id nulo) e conta sem perfil também.
-- * Fora disso, o nome sai como "Primeiro I." (primeiro nome e inicial do
--   último sobrenome) ou "Jogador", e a foto sai nula. Nas listas de amigos
--   e turmas, username e user_id também saem nulos.
-- * Membro que cancelou (attendance = 'cancelled') não conta como vínculo:
--   private.is_active_group_member entra na isenção e em
--   private.group_members_are_readable (policy group_members_select).
-- * authenticated perde o SELECT direto em friendships e crew_members. Em
--   crews perde a coluna created_by e só vê a linha de turma que aceitou;
--   o app só usa as funções. list_my_crews esconde também o created_by do
--   criador menor sem vínculo, inclusive depois que ele exclui a conta.
--
-- Assinaturas e colunas de retorno não mudam. Não aplicar em produção sem
-- o ok do Nícolas.

create or replace function private.masked_player_name(p_raw text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v_clean text;
  v_buf text := '';
  v_ch text;
  v_parts text[];
  v_first text;
  v_last text;
begin
  if pg_catalog.strpos(coalesce(p_raw, ''), '@') > 0 then
    return 'Jogador';
  end if;
  -- 1. Controles (\n, \t...) e os Default_Ignorable_Code_Point do Unicode
  --    (zero width, bidi, U+034F, fillers Hangul U+115F/U+1160/U+3164/
  --    U+FFA0, seletores de variação, BOM, tags, U+E0100...) viram espaço.
  --    Alguns são letra ou marca para o ICU e o passo 3 os manteria,
  --    colando duas palavras. Repetido depois do NFKC.
  v_clean := pg_catalog.regexp_replace(
    coalesce(p_raw, ''),
    '[\u0001-\u001F\u007F-\u009F\u00AD\u034F\u061C\u115F\u1160\u17B4\u17B5\u180B-\u180F\u200B-\u200F\u202A-\u202E\u2060-\u206F\u3164\uFE00-\uFE0F\uFEFF\uFFA0\uFFF0-\uFFF8\U0001BCA0-\U0001BCA3\U0001D173-\U0001D17A\U000E0000-\U000E0FFF]',
    ' ',
    'g'
  );
  -- 2. Caractere não atribuído na tabela Unicode do próprio Postgres
  --    (unicode_assigned, PG 17; produção é 17.11) vira espaço. O ICU pode
  --    conhecer uma versão mais nova e tratar como letra (ex.: U+105C0).
  foreach v_ch in array coalesce(pg_catalog.regexp_split_to_array(v_clean, ''), '{}'::text[]) loop
    if not pg_catalog.unicode_assigned(v_ch) then
      v_ch := ' ';
    end if;
    v_buf := v_buf || v_ch;
  end loop;
  -- 3. Separa as palavras ANTES do NFKC: tudo o que não é letra vira
  --    espaço, sem lista de proibidos. [:alpha:] com a collation ICU
  --    "und-x-icu" fixa (produção é ICU en-US; o teste local é libc
  --    C.UTF-8), então letra = categoria L* do Unicode em qualquer banco
  --    UTF-8. Símbolos que o NFKC transformaria em letra (Ⓐ, ™, Ⅳ, №,
  --    radicais Kangxi) já separam aqui, em vez de colar o sobrenome.
  --    O ICU não conta marca combinante (Mn/Mc/Me) como letra, e o NFKC não
  --    compõe todas ("q" + U+0303, sinais vocálicos e virama do devanágari),
  --    então a classe também mantém as marcas: as faixas abaixo são
  --    exatamente as categorias Mn, Mc e Me do Unicode 15.1, tiradas de
  --    unicodedata (gerado por script), menos os Default_Ignorable já
  --    trocados no passo 1. São faixas de caracteres permitidos.
  v_clean := pg_catalog.regexp_replace(
    v_buf collate pg_catalog."und-x-icu",
    '[^[:alpha:]\u0300-\u034E\u0350-\u036F\u0483-\u0489\u0591-\u05BD\u05BF\u05C1-\u05C2\u05C4-\u05C5\u05C7\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06DC\u06DF-\u06E4\u06E7-\u06E8\u06EA-\u06ED\u0711\u0730-\u074A\u07A6-\u07B0\u07EB-\u07F3\u07FD\u0816-\u0819\u081B-\u0823\u0825-\u0827\u0829-\u082D\u0859-\u085B\u0898-\u089F\u08CA-\u08E1\u08E3-\u0903\u093A-\u093C\u093E-\u094F\u0951-\u0957\u0962-\u0963\u0981-\u0983\u09BC\u09BE-\u09C4\u09C7-\u09C8\u09CB-\u09CD\u09D7\u09E2-\u09E3\u09FE\u0A01-\u0A03\u0A3C\u0A3E-\u0A42\u0A47-\u0A48\u0A4B-\u0A4D\u0A51\u0A70-\u0A71\u0A75\u0A81-\u0A83\u0ABC\u0ABE-\u0AC5\u0AC7-\u0AC9\u0ACB-\u0ACD\u0AE2-\u0AE3\u0AFA-\u0AFF\u0B01-\u0B03\u0B3C\u0B3E-\u0B44\u0B47-\u0B48\u0B4B-\u0B4D\u0B55-\u0B57\u0B62-\u0B63\u0B82\u0BBE-\u0BC2\u0BC6-\u0BC8\u0BCA-\u0BCD\u0BD7\u0C00-\u0C04\u0C3C\u0C3E-\u0C44\u0C46-\u0C48\u0C4A-\u0C4D\u0C55-\u0C56\u0C62-\u0C63\u0C81-\u0C83\u0CBC\u0CBE-\u0CC4\u0CC6-\u0CC8\u0CCA-\u0CCD\u0CD5-\u0CD6\u0CE2-\u0CE3\u0CF3\u0D00-\u0D03\u0D3B-\u0D3C\u0D3E-\u0D44\u0D46-\u0D48\u0D4A-\u0D4D\u0D57\u0D62-\u0D63\u0D81-\u0D83\u0DCA\u0DCF-\u0DD4\u0DD6\u0DD8-\u0DDF\u0DF2-\u0DF3\u0E31\u0E34-\u0E3A\u0E47-\u0E4E\u0EB1\u0EB4-\u0EBC\u0EC8-\u0ECE\u0F18-\u0F19\u0F35\u0F37\u0F39\u0F3E-\u0F3F\u0F71-\u0F84\u0F86-\u0F87\u0F8D-\u0F97\u0F99-\u0FBC\u0FC6\u102B-\u103E\u1056-\u1059\u105E-\u1060\u1062-\u1064\u1067-\u106D\u1071-\u1074\u1082-\u108D\u108F\u109A-\u109D\u135D-\u135F\u1712-\u1715\u1732-\u1734\u1752-\u1753\u1772-\u1773\u17B6-\u17D3\u17DD\u1885-\u1886\u18A9\u1920-\u192B\u1930-\u193B\u1A17-\u1A1B\u1A55-\u1A5E\u1A60-\u1A7C\u1A7F\u1AB0-\u1ACE\u1B00-\u1B04\u1B34-\u1B44\u1B6B-\u1B73\u1B80-\u1B82\u1BA1-\u1BAD\u1BE6-\u1BF3\u1C24-\u1C37\u1CD0-\u1CD2\u1CD4-\u1CE8\u1CED\u1CF4\u1CF7-\u1CF9\u1DC0-\u1DFF\u20D0-\u20F0\u2CEF-\u2CF1\u2D7F\u2DE0-\u2DFF\u302A-\u302F\u3099-\u309A\uA66F-\uA672\uA674-\uA67D\uA69E-\uA69F\uA6F0-\uA6F1\uA802\uA806\uA80B\uA823-\uA827\uA82C\uA880-\uA881\uA8B4-\uA8C5\uA8E0-\uA8F1\uA8FF\uA926-\uA92D\uA947-\uA953\uA980-\uA983\uA9B3-\uA9C0\uA9E5\uAA29-\uAA36\uAA43\uAA4C-\uAA4D\uAA7B-\uAA7D\uAAB0\uAAB2-\uAAB4\uAAB7-\uAAB8\uAABE-\uAABF\uAAC1\uAAEB-\uAAEF\uAAF5-\uAAF6\uABE3-\uABEA\uABEC-\uABED\uFB1E\uFE20-\uFE2F\U000101FD\U000102E0\U00010376-\U0001037A\U00010A01-\U00010A03\U00010A05-\U00010A06\U00010A0C-\U00010A0F\U00010A38-\U00010A3A\U00010A3F\U00010AE5-\U00010AE6\U00010D24-\U00010D27\U00010EAB-\U00010EAC\U00010EFD-\U00010EFF\U00010F46-\U00010F50\U00010F82-\U00010F85\U00011000-\U00011002\U00011038-\U00011046\U00011070\U00011073-\U00011074\U0001107F-\U00011082\U000110B0-\U000110BA\U000110C2\U00011100-\U00011102\U00011127-\U00011134\U00011145-\U00011146\U00011173\U00011180-\U00011182\U000111B3-\U000111C0\U000111C9-\U000111CC\U000111CE-\U000111CF\U0001122C-\U00011237\U0001123E\U00011241\U000112DF-\U000112EA\U00011300-\U00011303\U0001133B-\U0001133C\U0001133E-\U00011344\U00011347-\U00011348\U0001134B-\U0001134D\U00011357\U00011362-\U00011363\U00011366-\U0001136C\U00011370-\U00011374\U00011435-\U00011446\U0001145E\U000114B0-\U000114C3\U000115AF-\U000115B5\U000115B8-\U000115C0\U000115DC-\U000115DD\U00011630-\U00011640\U000116AB-\U000116B7\U0001171D-\U0001172B\U0001182C-\U0001183A\U00011930-\U00011935\U00011937-\U00011938\U0001193B-\U0001193E\U00011940\U00011942-\U00011943\U000119D1-\U000119D7\U000119DA-\U000119E0\U000119E4\U00011A01-\U00011A0A\U00011A33-\U00011A39\U00011A3B-\U00011A3E\U00011A47\U00011A51-\U00011A5B\U00011A8A-\U00011A99\U00011C2F-\U00011C36\U00011C38-\U00011C3F\U00011C92-\U00011CA7\U00011CA9-\U00011CB6\U00011D31-\U00011D36\U00011D3A\U00011D3C-\U00011D3D\U00011D3F-\U00011D45\U00011D47\U00011D8A-\U00011D8E\U00011D90-\U00011D91\U00011D93-\U00011D97\U00011EF3-\U00011EF6\U00011F00-\U00011F01\U00011F03\U00011F34-\U00011F3A\U00011F3E-\U00011F42\U00013440\U00013447-\U00013455\U00016AF0-\U00016AF4\U00016B30-\U00016B36\U00016F4F\U00016F51-\U00016F87\U00016F8F-\U00016F92\U00016FE4\U00016FF0-\U00016FF1\U0001BC9D-\U0001BC9E\U0001CF00-\U0001CF2D\U0001CF30-\U0001CF46\U0001D165-\U0001D169\U0001D16D-\U0001D172\U0001D17B-\U0001D182\U0001D185-\U0001D18B\U0001D1AA-\U0001D1AD\U0001D242-\U0001D244\U0001DA00-\U0001DA36\U0001DA3B-\U0001DA6C\U0001DA75\U0001DA84\U0001DA9B-\U0001DA9F\U0001DAA1-\U0001DAAF\U0001E000-\U0001E006\U0001E008-\U0001E018\U0001E01B-\U0001E021\U0001E023-\U0001E024\U0001E026-\U0001E02A\U0001E08F\U0001E130-\U0001E136\U0001E2AE\U0001E2EC-\U0001E2EF\U0001E4EC-\U0001E4EF\U0001E8D0-\U0001E8D6\U0001E944-\U0001E94A]+',
    ' ',
    'g'
  );
  -- 4. NFKC com as palavras já separadas: largura cheia, ligaduras e acento
  --    combinado viram a forma comum ("Jose" + U+0301 vira "José"). O NFKC
  --    nunca tira o espaço U+0020, então não junta palavras; o que ele
  --    gerar de não letra ainda passa pelos passos 1 e 3 de novo, que só
  --    separam mais.
  v_clean := pg_catalog.normalize(v_clean, 'NFKC');
  v_clean := pg_catalog.regexp_replace(
    v_clean,
    '[\u0001-\u001F\u007F-\u009F\u00AD\u034F\u061C\u115F\u1160\u17B4\u17B5\u180B-\u180F\u200B-\u200F\u202A-\u202E\u2060-\u206F\u3164\uFE00-\uFE0F\uFEFF\uFFA0\uFFF0-\uFFF8\U0001BCA0-\U0001BCA3\U0001D173-\U0001D17A\U000E0000-\U000E0FFF]',
    ' ',
    'g'
  );
  v_clean := pg_catalog.regexp_replace(
    v_clean collate pg_catalog."und-x-icu",
    '[^[:alpha:]\u0300-\u034E\u0350-\u036F\u0483-\u0489\u0591-\u05BD\u05BF\u05C1-\u05C2\u05C4-\u05C5\u05C7\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06DC\u06DF-\u06E4\u06E7-\u06E8\u06EA-\u06ED\u0711\u0730-\u074A\u07A6-\u07B0\u07EB-\u07F3\u07FD\u0816-\u0819\u081B-\u0823\u0825-\u0827\u0829-\u082D\u0859-\u085B\u0898-\u089F\u08CA-\u08E1\u08E3-\u0903\u093A-\u093C\u093E-\u094F\u0951-\u0957\u0962-\u0963\u0981-\u0983\u09BC\u09BE-\u09C4\u09C7-\u09C8\u09CB-\u09CD\u09D7\u09E2-\u09E3\u09FE\u0A01-\u0A03\u0A3C\u0A3E-\u0A42\u0A47-\u0A48\u0A4B-\u0A4D\u0A51\u0A70-\u0A71\u0A75\u0A81-\u0A83\u0ABC\u0ABE-\u0AC5\u0AC7-\u0AC9\u0ACB-\u0ACD\u0AE2-\u0AE3\u0AFA-\u0AFF\u0B01-\u0B03\u0B3C\u0B3E-\u0B44\u0B47-\u0B48\u0B4B-\u0B4D\u0B55-\u0B57\u0B62-\u0B63\u0B82\u0BBE-\u0BC2\u0BC6-\u0BC8\u0BCA-\u0BCD\u0BD7\u0C00-\u0C04\u0C3C\u0C3E-\u0C44\u0C46-\u0C48\u0C4A-\u0C4D\u0C55-\u0C56\u0C62-\u0C63\u0C81-\u0C83\u0CBC\u0CBE-\u0CC4\u0CC6-\u0CC8\u0CCA-\u0CCD\u0CD5-\u0CD6\u0CE2-\u0CE3\u0CF3\u0D00-\u0D03\u0D3B-\u0D3C\u0D3E-\u0D44\u0D46-\u0D48\u0D4A-\u0D4D\u0D57\u0D62-\u0D63\u0D81-\u0D83\u0DCA\u0DCF-\u0DD4\u0DD6\u0DD8-\u0DDF\u0DF2-\u0DF3\u0E31\u0E34-\u0E3A\u0E47-\u0E4E\u0EB1\u0EB4-\u0EBC\u0EC8-\u0ECE\u0F18-\u0F19\u0F35\u0F37\u0F39\u0F3E-\u0F3F\u0F71-\u0F84\u0F86-\u0F87\u0F8D-\u0F97\u0F99-\u0FBC\u0FC6\u102B-\u103E\u1056-\u1059\u105E-\u1060\u1062-\u1064\u1067-\u106D\u1071-\u1074\u1082-\u108D\u108F\u109A-\u109D\u135D-\u135F\u1712-\u1715\u1732-\u1734\u1752-\u1753\u1772-\u1773\u17B6-\u17D3\u17DD\u1885-\u1886\u18A9\u1920-\u192B\u1930-\u193B\u1A17-\u1A1B\u1A55-\u1A5E\u1A60-\u1A7C\u1A7F\u1AB0-\u1ACE\u1B00-\u1B04\u1B34-\u1B44\u1B6B-\u1B73\u1B80-\u1B82\u1BA1-\u1BAD\u1BE6-\u1BF3\u1C24-\u1C37\u1CD0-\u1CD2\u1CD4-\u1CE8\u1CED\u1CF4\u1CF7-\u1CF9\u1DC0-\u1DFF\u20D0-\u20F0\u2CEF-\u2CF1\u2D7F\u2DE0-\u2DFF\u302A-\u302F\u3099-\u309A\uA66F-\uA672\uA674-\uA67D\uA69E-\uA69F\uA6F0-\uA6F1\uA802\uA806\uA80B\uA823-\uA827\uA82C\uA880-\uA881\uA8B4-\uA8C5\uA8E0-\uA8F1\uA8FF\uA926-\uA92D\uA947-\uA953\uA980-\uA983\uA9B3-\uA9C0\uA9E5\uAA29-\uAA36\uAA43\uAA4C-\uAA4D\uAA7B-\uAA7D\uAAB0\uAAB2-\uAAB4\uAAB7-\uAAB8\uAABE-\uAABF\uAAC1\uAAEB-\uAAEF\uAAF5-\uAAF6\uABE3-\uABEA\uABEC-\uABED\uFB1E\uFE20-\uFE2F\U000101FD\U000102E0\U00010376-\U0001037A\U00010A01-\U00010A03\U00010A05-\U00010A06\U00010A0C-\U00010A0F\U00010A38-\U00010A3A\U00010A3F\U00010AE5-\U00010AE6\U00010D24-\U00010D27\U00010EAB-\U00010EAC\U00010EFD-\U00010EFF\U00010F46-\U00010F50\U00010F82-\U00010F85\U00011000-\U00011002\U00011038-\U00011046\U00011070\U00011073-\U00011074\U0001107F-\U00011082\U000110B0-\U000110BA\U000110C2\U00011100-\U00011102\U00011127-\U00011134\U00011145-\U00011146\U00011173\U00011180-\U00011182\U000111B3-\U000111C0\U000111C9-\U000111CC\U000111CE-\U000111CF\U0001122C-\U00011237\U0001123E\U00011241\U000112DF-\U000112EA\U00011300-\U00011303\U0001133B-\U0001133C\U0001133E-\U00011344\U00011347-\U00011348\U0001134B-\U0001134D\U00011357\U00011362-\U00011363\U00011366-\U0001136C\U00011370-\U00011374\U00011435-\U00011446\U0001145E\U000114B0-\U000114C3\U000115AF-\U000115B5\U000115B8-\U000115C0\U000115DC-\U000115DD\U00011630-\U00011640\U000116AB-\U000116B7\U0001171D-\U0001172B\U0001182C-\U0001183A\U00011930-\U00011935\U00011937-\U00011938\U0001193B-\U0001193E\U00011940\U00011942-\U00011943\U000119D1-\U000119D7\U000119DA-\U000119E0\U000119E4\U00011A01-\U00011A0A\U00011A33-\U00011A39\U00011A3B-\U00011A3E\U00011A47\U00011A51-\U00011A5B\U00011A8A-\U00011A99\U00011C2F-\U00011C36\U00011C38-\U00011C3F\U00011C92-\U00011CA7\U00011CA9-\U00011CB6\U00011D31-\U00011D36\U00011D3A\U00011D3C-\U00011D3D\U00011D3F-\U00011D45\U00011D47\U00011D8A-\U00011D8E\U00011D90-\U00011D91\U00011D93-\U00011D97\U00011EF3-\U00011EF6\U00011F00-\U00011F01\U00011F03\U00011F34-\U00011F3A\U00011F3E-\U00011F42\U00013440\U00013447-\U00013455\U00016AF0-\U00016AF4\U00016B30-\U00016B36\U00016F4F\U00016F51-\U00016F87\U00016F8F-\U00016F92\U00016FE4\U00016FF0-\U00016FF1\U0001BC9D-\U0001BC9E\U0001CF00-\U0001CF2D\U0001CF30-\U0001CF46\U0001D165-\U0001D169\U0001D16D-\U0001D172\U0001D17B-\U0001D182\U0001D185-\U0001D18B\U0001D1AA-\U0001D1AD\U0001D242-\U0001D244\U0001DA00-\U0001DA36\U0001DA3B-\U0001DA6C\U0001DA75\U0001DA84\U0001DA9B-\U0001DA9F\U0001DAA1-\U0001DAAF\U0001E000-\U0001E006\U0001E008-\U0001E018\U0001E01B-\U0001E021\U0001E023-\U0001E024\U0001E026-\U0001E02A\U0001E08F\U0001E130-\U0001E136\U0001E2AE\U0001E2EC-\U0001E2EF\U0001E4EC-\U0001E4EF\U0001E8D0-\U0001E8D6\U0001E944-\U0001E94A]+',
    ' ',
    'g'
  );
  v_parts := pg_catalog.regexp_split_to_array(pg_catalog.btrim(v_clean), ' +');
  v_first := pg_catalog.left(coalesce(v_parts[1], ''), 24);
  if v_first = '' then
    return 'Jogador';
  end if;
  if pg_catalog.array_length(v_parts, 1) < 2 then
    return v_first;
  end if;
  v_last := v_parts[pg_catalog.array_length(v_parts, 1)];
  return v_first || ' ' || pg_catalog.upper(pg_catalog.left(v_last, 1)) || '.';
end;
$$;

comment on function private.masked_player_name(text) is
  'Nome de menor para quem não tem vínculo: primeiro nome e inicial do último sobrenome com ponto ("Ana S."), só o primeiro nome quando não há sobrenome, ou "Jogador" quando vazio ou com @. Antes de dividir: controles, Default_Ignorable e não atribuídos viram espaço, todo caractere que não é letra ([:alpha:] na collation und-x-icu) nem marca combinante vira separador, e só então aplica NFKC (e filtra de novo).';

revoke all on function private.masked_player_name(text)
  from public, anon, authenticated;
grant execute on function private.masked_player_name(text) to service_role;

-- Membro que cancelou não é mais vínculo. private.is_group_member não
-- olha attendance e continua igual para quem já a usa.
create or replace function private.is_active_group_member(gid uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.group_members m
    where m.group_id = gid
      and m.user_id = (select auth.uid())
      and m.attendance <> 'cancelled'
  );
$$;

comment on function private.is_active_group_member(uuid) is
  'Quem chama ocupa o grupo (attendance diferente de cancelled). Para vínculo de leitura de membros.';

revoke all on function private.is_active_group_member(uuid) from public;
grant execute on function private.is_active_group_member(uuid)
  to anon, authenticated, service_role;

-- A policy group_members_select usa esta função. Igual à do
-- 20261231120000, só trocando is_group_member por is_active_group_member:
-- quem cancelou segue lendo a própria linha pela policy (user_id), mas não
-- as dos outros.
create or replace function private.group_members_are_readable(gid uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select
    (select auth.uid()) is not null
    and (
      private.is_admin_aal2()
      or private.is_active_group_member(gid)
      or exists (
        select 1
        from public.groups g
        where g.id = gid
          and (
            g.created_by = (select auth.uid())
            or private.owns_venue(g.venue_id)
          )
      )
    );
$$;

comment on function private.group_members_are_readable(uuid) is
  'Membro ativo (não cancelado), criador, dono da casa do grupo ou admin com sessão aal2. Exige login.';

revoke all on function private.group_members_are_readable(uuid) from public;
grant execute on function private.group_members_are_readable(uuid)
  to authenticated, service_role;

create or replace function public.group_members_public(p_group_ids uuid[])
returns table (
  group_id uuid,
  display_name text,
  avatar text,
  is_creator boolean,
  confirmed boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    m.group_id,
    case
      when shown.full_identity then m.display_name
      else private.masked_player_name(m.display_name)
    end as display_name,
    case
      when shown.full_identity then m.profile_avatar_url
      else null
    end as avatar,
    m.is_creator,
    (m.attendance = 'confirmed') as confirmed
  from public.group_members m
  join public.groups g on g.id = m.group_id
  left join public.profiles p on p.id = m.user_id
  cross join lateral (
    select (
      coalesce(private.is_adult(p.birth_date), false)
      or (m.user_id is not null and m.user_id = (select auth.uid()))
      or private.is_active_group_member(g.id)
      or g.created_by = (select auth.uid())
      or private.owns_venue(g.venue_id)
      or private.is_admin_aal2()
    ) as full_identity
  ) shown
  where p_group_ids is not null
    and m.group_id = any (p_group_ids)
    and m.attendance <> 'cancelled'
    and (
      private.venue_is_visible(g.venue_id)
      or g.created_by = (select auth.uid())
      or private.is_group_member(g.id)
    )
  order by m.joined_at, m.id;
$$;

comment on function public.group_members_public(uuid[]) is
  'Roster público: group_id, display_name, avatar, is_creator e confirmed. Sem user_id, pagamento, reembolso ou invited_by. Ordem: joined_at, id. Menor de 18 anos, birth_date nula (tratada como menor até ser informada), convidado sem conta ou conta sem perfil saem com nome mascarado ("Ana S." ou "Jogador") e avatar nulo, exceto para o próprio membro, membro do grupo, criador do grupo, dono da casa e admin em aal2.';

revoke all on function public.group_members_public(uuid[]) from public;
grant execute on function public.group_members_public(uuid[])
  to anon, authenticated, service_role;

-- Pedido de amizade pendente ou bloqueado não é vínculo: quem mandou o
-- pedido a um menor vê só o nome mascarado, sem foto, até ele aceitar.
create or replace function public.list_my_friends()
returns table (
  friendship_id uuid,
  user_id uuid,
  username text,
  display_name text,
  status text,
  incoming boolean,
  avatar_url text
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    f.id,
    case
      when f.status in ('accepted', 'blocked')
        or coalesce(private.is_adult(p.birth_date), false)
        then p.id
      else null
    end,
    case
      when f.status = 'accepted' or coalesce(private.is_adult(p.birth_date), false)
        then p.username
      else null
    end,
    case
      when f.status = 'accepted' or coalesce(private.is_adult(p.birth_date), false)
        then p.display_name
      else private.masked_player_name(p.display_name)
    end,
    f.status,
    f.addressee_id = auth.uid(),
    case
      when f.status = 'accepted' or coalesce(private.is_adult(p.birth_date), false)
        then p.avatar_url
      else null
    end
  from public.friendships f
  join public.profiles p
    on p.id = case
      when f.requester_id = auth.uid() then f.addressee_id
      else f.requester_id
    end
  where auth.uid() is not null
    and (f.requester_id = auth.uid() or f.addressee_id = auth.uid())
    and (f.status <> 'blocked' or f.blocked_by = auth.uid());
$$;

comment on function public.list_my_friends() is
  'Amigos e pedidos da conta. Menor de 18 anos ou birth_date nula (tratada como menor) só sai com nome completo e foto quando a amizade foi aceita; antes disso, nome mascarado, avatar e username nulos, e user_id nulo (exceto em quem a própria conta bloqueou, porque o desbloqueio usa o id que ela já tinha).';

revoke all on function public.list_my_friends() from public, anon, authenticated;
grant execute on function public.list_my_friends() to authenticated, service_role;

-- Convidado que ainda não entrou na turma não é vínculo: vê o menor
-- mascarado, a não ser que já seja amigo aceito dele.
create or replace function public.list_my_crews()
returns table (
  crew_id uuid,
  crew_name text,
  photo_path text,
  created_by uuid,
  my_status text,
  member_id uuid,
  member_name text,
  member_username text,
  member_status text,
  member_avatar_url text
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    c.id,
    c.name,
    c.photo_path,
    case when creator.full_identity then c.created_by else null end,
    mine.status,
    case when shown.full_identity then m.user_id else null end,
    case
      when shown.full_identity then p.display_name
      else private.masked_player_name(p.display_name)
    end,
    case when shown.full_identity then p.username else null end,
    m.status,
    case when shown.full_identity then p.avatar_url else null end
  from public.crews c
  join public.crew_members mine
    on mine.crew_id = c.id
   and mine.user_id = auth.uid()
   and mine.status in ('invited', 'accepted')
  join public.crew_members m
    on m.crew_id = c.id
   and m.status <> 'left'
  join public.profiles p on p.id = m.user_id
  cross join lateral (
    select (
      coalesce(private.is_adult(p.birth_date), false)
      or m.user_id = auth.uid()
      or (mine.status = 'accepted' and m.status = 'accepted')
      or private.users_are_friends(auth.uid(), m.user_id)
    ) as full_identity
  ) shown
  left join public.profiles cp on cp.id = c.created_by
  left join public.crew_members cm
    on cm.crew_id = c.id
   and cm.user_id = c.created_by
  cross join lateral (
    select (
      coalesce(private.is_adult(cp.birth_date), false)
      or c.created_by = auth.uid()
      or (mine.status = 'accepted' and cm.status = 'accepted')
      or private.users_are_friends(auth.uid(), c.created_by)
    ) as full_identity
  ) creator
  where auth.uid() is not null
    and c.deleted_at is null;
$$;

comment on function public.list_my_crews() is
  'Turmas da conta. Menor de 18 anos ou birth_date nula (tratada como menor) só sai com nome completo e foto para quem está na turma aceita junto com ele ou é amigo aceito; convite pendente vê nome mascarado e member_id, username e avatar nulos. created_by sai nulo quando o criador é menor sem esse vínculo.';

revoke all on function public.list_my_crews() from public, anon, authenticated;
grant execute on function public.list_my_crews() to authenticated, service_role;

-- Sem leitura direta das tabelas sociais. Um estranho com pedido pendente
-- lia addressee_id em friendships, e um convidado de turma lia os user_id
-- de crew_members e o created_by de crews, inclusive de menores. Todo
-- acesso do app passa pelas funções SECURITY DEFINER (list_my_friends,
-- list_my_crews, request_friend_*, respond_*, create_crew, leave_crew,
-- delete_crew, block_user, unblock_user, remove_friend, *_with_party,
-- export_my_data, delete_my_account). Nenhuma tela, Edge Function, site ou
-- policy lê friendships nem crew_members como authenticated. As policies
-- delas ficam, sem efeito enquanto não houver GRANT.
revoke select on table public.friendships from authenticated;
revoke select on table public.crew_members from authenticated;

-- crews: authenticated perde o SELECT da tabela e recebe de volta só as
-- colunas sem identificador de pessoa. created_by fica sem leitura direta:
-- quando o criador menor exclui a conta, delete_my_account apaga a linha
-- dele em crew_members e zera birth_date, mas a turma continua, e qualquer
-- membro aceito leria created_by na tabela. O criador só chega por
-- list_my_crews, com a máscara. A tabela inteira não sai porque
-- tests/private_usage.sql (main) ainda faz count(*) em crews como
-- authenticated; nenhuma tela, Edge Function, site, view ou função
-- SECURITY INVOKER lê crews. A linha continua só para membro aceito.
revoke select on table public.crews from authenticated;
grant select (id, name, photo_path, created_at, deleted_at)
  on table public.crews to authenticated;

create or replace function private.is_accepted_crew_member(p_crew_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.crew_members
    where crew_id = p_crew_id
      and user_id = (select auth.uid())
      and status = 'accepted'
  );
$$;

comment on function private.is_accepted_crew_member(uuid) is
  'Quem chama aceitou a turma. Convidado não conta. Usada pela policy crews_select.';

revoke all on function private.is_accepted_crew_member(uuid) from public, anon;
grant execute on function private.is_accepted_crew_member(uuid) to authenticated;

drop policy if exists crews_select on public.crews;
create policy crews_select on public.crews
  for select to authenticated
  using (
    deleted_at is null
    and private.is_accepted_crew_member(id)
  );

do $$
begin
  if exists (select 1 from pg_roles where rolname = 'bot_readonly') then
    revoke all on function public.group_members_public(uuid[]) from bot_readonly;
    revoke all on function public.list_my_friends() from bot_readonly;
    revoke all on function public.list_my_crews() from bot_readonly;
    revoke all on function private.masked_player_name(text) from bot_readonly;
    revoke all on function private.is_active_group_member(uuid) from bot_readonly;
    revoke all on function private.group_members_are_readable(uuid) from bot_readonly;
    revoke all on table public.friendships from bot_readonly;
    revoke all on table public.crew_members from bot_readonly;
    revoke all on table public.crews from bot_readonly;
    revoke all on function private.is_accepted_crew_member(uuid) from bot_readonly;
  end if;
end
$$;
