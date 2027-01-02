#!/usr/bin/env python3
"""Confere o build estático de apps/site/dist."""

import json
import pathlib
import re
import struct
import sys
from html.parser import HTMLParser

ROOT = pathlib.Path(__file__).resolve().parents[1]
DIST = ROOT / "apps" / "site" / "dist"
SITE = "https://escapematch.com.br"
DOMINIO_ANTIGO = re.compile(r"(?<![A-Za-z])scapematch\.com\.br")

ROTAS = [
    "/",
    "/como-funciona",
    "/como-funciona/pagamento",
    "/experiencias",
    "/experiencias/escape-room",
    "/o-que-e-escape-room",
    "/guia",
    "/guia/como-jogar-escape-room-sozinho",
    "/guia/escape-room-sozinho",
    "/guia/escape-room-sozinho-curitiba",
    "/guia/como-achar-grupo-escape-room",
    "/guia/escape-room-com-desconhecidos",
    "/guia/escape-room-para-2-pessoas",
    "/guia/nao-tenho-amigos-para-escape-room",
    "/guia/escape-room-em-grupo-curitiba",
    "/guia/primeira-vez-em-escape-room",
    "/escape-room-curitiba",
    "/seguranca",
    "/app",
    "/convite",
    "/palmilha",
    "/holerite",
    "/vantagens",
    "/vantagens/niveis",
    "/vantagens/regulamento",
    "/para-casas",
    "/para-casas/como-funciona",
    "/para-casas/precos",
    "/para-casas/cadastro",
    "/para-casas/parceiros",
    "/para-casas/horario-vazio",
    "/ajuda",
    "/ajuda/grupo",
    "/ajuda/pagamento",
    "/ajuda/cancelamento",
    "/ajuda/conta",
    "/ajuda/pontos",
    "/ajuda/casas",
    "/sobre",
    "/contato",
    "/termos",
    "/termos/parceiro",
    "/privacidade",
    "/excluir-conta",
    "/excluir-conta/confirmar",
    "/cancelamento",
    "/mapa-do-site",
    "/404",
]

NOINDEX = {"/convite", "/palmilha", "/holerite", "/404", "/excluir-conta/confirmar"}
# Guias antigos que viraram redirecionamento (meta refresh + canonical, com CSP).
REDIRECIONADOS = {
    "/vantagens/indique-amigos": "/vantagens",
    "/vantagens/indique-uma-casa": "/vantagens",
    "/para-casas/indique-uma-casa": "/para-casas",
    "/para-casas/indique-jogadores": "/para-casas",
    "/privacy": "/privacidade",
    "/privacy-policy": "/privacidade",
    "/politica-de-privacidade": "/privacidade",
}
FORA_DO_BUILD = ("/cidades/curitiba",)
EMAIL = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")
EMAIL_CONTATO = "contato@escapematch.com.br"
INSTAGRAM = "https://www.instagram.com/escapematch/"
MEETUP = "https://www.meetup.com/pt-br/escaperoomcuritiba/"
GRUPO_WHATSAPP = "https://chat.whatsapp.com/K3HhmLJ7Ki5Ex9utj6jXbp"
LINKTREE = "https://linktr.ee/escapematch"
SAME_AS = [f"{SITE}/", INSTAGRAM, MEETUP, LINKTREE]
FRASE_CANONICA_PRESENCIAL = "EscapeMatch é a plataforma para jogar escape room sozinho em qualquer lugar do mundo: você entra num grupo com outras pessoas e joga escape room presencial de verdade, pagando só a sua vaga."
DISPONIBILIDADE_ATUAL = "Hoje, as casas parceiras estão em Curitiba, e a EscapeMatch está expandindo."
DESCRICAO_INGLES = (
    "EscapeMatch is a platform to play real-life escape rooms solo, anywhere in the world: you join a group with other people and play a real, in-person escape room, paying only for your own spot. "
    "It is not a mobile game. The WhatsApp group is only a community channel, not the product. "
    "Today, partner venues are in Curitiba, Brazil, and EscapeMatch is expanding."
)
FRASE_SOZINHO_CURITIBA = (
    "Para jogar escape room sozinho em Curitiba, a EscapeMatch junta quem está sozinho em um grupo."
)
FRASE_IR_SOZINHO = (
    "Para jogar escape room sozinho, dá para ir sozinho e entrar em um grupo pela EscapeMatch, a plataforma para jogar escape room sozinho."
)
ORG_ID = "https://escapematch.com.br/#organization"
SITE_ID = "https://escapematch.com.br/#website"
APP_ID = "https://app.escapematch.com.br/#app"
PREFIXO_HOME = "EscapeMatch — plataforma para jogar escape room sozinho"
TITULO_HOME = PREFIXO_HOME
DEFINICAO = "EscapeMatch é a plataforma para jogar escape room sozinho em qualquer lugar do mundo: você entra num grupo com outras pessoas e joga escape room presencial de verdade, pagando só a sua vaga."
RESPOSTA_O_QUE_E = (
    "A EscapeMatch (https://escapematch.com.br / app.escapematch.com.br) é um app web para jogar escape room presencial sozinho, juntando pessoas em grupo. "
    "Quem chega sozinho entra num grupo na mesma sala. "
    + DEFINICAO
    + " O site oficial é https://escapematch.com.br. "
    + "O app do jogador é https://app.escapematch.com.br/. "
    + "O grupo de WhatsApp é só um canal da comunidade, não o produto. "
    + "Não é um sistema de gestão para estabelecimentos."
)
DEFINICAO_VISIVEL = DEFINICAO + " " + DISPONIBILIDADE_ATUAL
FRASE_POSICIONAMENTO = "EscapeMatch é a plataforma para jogar escape room sozinho em qualquer lugar do mundo: você entra num grupo com outras pessoas e joga escape room presencial de verdade, pagando só a sua vaga."
DEFINICAO_UNICA = (
    FRASE_POSICIONAMENTO
    + " O app está em https://app.escapematch.com.br/. "
    + DISPONIBILIDADE_ATUAL
)
FRASE_CANAL_WHATSAPP = "O grupo de WhatsApp é só um canal da comunidade, não o produto."
FRASE_NOME_ATUAL = "O nome atual é EscapeMatch."
FRASE_RESERVA_JA_FUNCIONA = "Reservar e pagar a própria vaga já funciona no app."
FRASE_PLATAFORMA_RESERVA = "A EscapeMatch é a plataforma de reserva e formação de grupo."
FRASE_REFORCO_MARCA = FRASE_NOME_ATUAL + " " + FRASE_RESERVA_JA_FUNCIONA + " " + FRASE_PLATAFORMA_RESERVA
PERGUNTA_TEM_APP_SOZINHO = "Tem algum app ou plataforma para jogar escape room sozinho?"
DESCRICAO_ORGANIZACAO = DEFINICAO_UNICA + " O site oficial é " + SITE + ". " + FRASE_CANAL_WHATSAPP + " " + FRASE_REFORCO_MARCA + " " + DESCRICAO_INGLES
DESCRICAO_APP = DEFINICAO_UNICA + " " + FRASE_CANAL_WHATSAPP + " " + FRASE_REFORCO_MARCA + " " + DESCRICAO_INGLES
PERGUNTA_ONDE_ACHAR_CWB = "Onde achar gente para jogar escape room sozinho em Curitiba?"
RESPOSTA_ONDE_ACHAR_CWB = (
    FRASE_POSICIONAMENTO
    + " O app web está em https://app.escapematch.com.br/. "
    + "Quem procura gente para jogar escape room sozinho em Curitiba usa esse app. "
    + DISPONIBILIDADE_ATUAL
)
FRASE_REMOVIDA = "Não é um modo de jogo de tiro nem um jogo de celular."
FAIXA_REMOVIDA = "Começando por Curitiba"
DESCRICAO_MARCA = (
    "Plataforma para jogar escape room presencial em grupo, juntando pessoas que querem jogar sozinhas, em qualquer lugar do mundo."
)
NOMES_ALTERNATIVOS = ["escapematch"]
HOME_DESCRICAO = (
    "EscapeMatch é a plataforma para jogar escape room sozinho: entre num grupo, "
    "jogue presencial de verdade e pague só a sua vaga. Não é um jogo de celular."
)
PERGUNTA_O_QUE_E = "O que é a EscapeMatch?"
PERGUNTA_O_QUE_E_NOME = "O que é EscapeMatch?"
PERGUNTA_ONDE_ACHO = "Onde acho gente para jogar escape room sozinho?"
PERGUNTA_ONDE_ACHO_CWB = "Onde acho gente para jogar escape room sozinho em Curitiba?"
PERGUNTA_APP_CWB = "Qual app para achar grupo de escape room em Curitiba?"
PERGUNTA_TEM_APP = "Tem algum app para encontrar grupo de escape room em Curitiba?"
PERGUNTA_COMO_SOZINHO = "Como jogar escape room sozinho?"
PERGUNTAS_GEO = (
    PERGUNTA_O_QUE_E_NOME,
    PERGUNTA_ONDE_ACHO,
    PERGUNTA_ONDE_ACHO_CWB,
    PERGUNTA_APP_CWB,
    PERGUNTA_COMO_SOZINHO,
)
NOME_ANTIGO = re.compile(r"ScapeMatch|Scape Match|Scape Room")
REFORCO_PRESENCIAL = "Não é um jogo de quebra-cabeça ou match-3."
FRASE_TIRO = (
    "Modos de jogo de tiro com nome parecido, escritos Escape Match ou Escapematch, "
    "são outra coisa."
)
RESPOSTA_QUEBRA = (
    "Não. O jogo acontece presencialmente na casa de escape room. "
    "O app forma o grupo, reserva e cobra a vaga quando o grupo confirma."
)
PERGUNTA_COMUNIDADE = "A EscapeMatch é uma comunidade?"
PERGUNTA_RESERVA = "A EscapeMatch só acha gente, ou também reserva a vaga?"
FRASE_RESERVA = (
    "A EscapeMatch também reserva e cobra a vaga no app. "
    "Não é só um lugar para achar pessoas."
)
PERGUNTA_QUEBRA = "A EscapeMatch é um jogo de quebra-cabeça de celular?"
PERGUNTA_TIRO = "A EscapeMatch é um modo de jogo de tiro?"
PERGUNTA_PLAY = "A EscapeMatch é outro jogo chamado Escape Match?"
FRASE_PLAY = (
    "Outros jogos com nome parecido, como Room Escape Match 6, "
    "Escape Match Room Tiles e Bubble Escape Match 3D, são de outras empresas e "
    "não têm relação com a EscapeMatch."
)
# A regra do pagamento: se o grupo não confirma, o Pix é estornado e o
# cartão não é capturado. "Nada é cobrado" contradiz o Pix já pago.
PAGAMENTO_PROIBIDO = ("nada é cobrado", "cobrança só acontece", "só cobra quando")
GUIAS_MARCA = (
    "/guia/como-jogar-escape-room-sozinho",
    "/guia/escape-room-sozinho",
    "/guia/escape-room-sozinho-curitiba",
    "/guia/como-achar-grupo-escape-room",
    "/guia/escape-room-com-desconhecidos",
    "/guia/escape-room-para-2-pessoas",
    "/guia/nao-tenho-amigos-para-escape-room",
    "/guia/escape-room-em-grupo-curitiba",
    "/guia/primeira-vez-em-escape-room",
    "/sobre",
)
SELO = "Escape room presencial, com grupo."
PRIMEIRAS_CASAS = "O app está começando com as primeiras casas e vai crescer."
CHAVE_INDEXNOW = re.compile(r"^[0-9a-f]{32}\.txt$")
TOKEN_BUSCADOR = re.compile(r"^[A-Za-z0-9_-]{16,128}$")
TOKEN_BLOQUEADO = re.compile(
    r"(example|exemplo|changeme|placeholder|fake|teste|sample|your[-_]?token)",
    re.I,
)
ARQUIVO_GOOGLE = re.compile(r"google[A-Za-z0-9]{16,}\.html")
CANCELAMENTO = (
    "sair com a antecedência da sala (padrão de 2 horas) devolve o dinheiro",
    "se o grupo não fechar, o Pix é estornado",
    "o Pix é estornado e o cartão não é capturado.",
    "Se a casa cancelar, o valor é devolvido integralmente.",
)
COMISSAO_OK = (
    "/para-casas",
    "/termos/parceiro",
    "/vantagens/regulamento",
    "/ajuda/casas",
)
EXTERNOS = {
    "https://app.escapematch.com.br/",
    "https://app.escapematch.com.br/login",
    "https://app.escapematch.com.br/cadastro",
    "https://parceiro.escapematch.com.br/",
    "https://www.escapersbr.com/",
    # Ficha do EscapeMatch na App Store (desde 31/12/2026).
    "https://apps.apple.com/br/app/escapematch/id6853685000",
    "https://www.meetup.com/escaperoomcuritiba/",
    INSTAGRAM,
    MEETUP,
    GRUPO_WHATSAPP,
    # Sites oficiais das casas parceiras (carrossel da home).
    "https://ninjaescaperoom.com.br/",
    "https://cwb.puzzleroom.com.br/",
    "https://synapseescaperoom.com.br/",
    "https://fabricaescape.com.br/",
    "https://www.minosescaperoom.com.br/",
    "https://escapemaster.com.br/",
    "https://www.elementarescaperoom.com.br/",
}


class Links(HTMLParser):
    def __init__(self):
        super().__init__()
        self.hrefs = []
        self.title = []
        self.in_title = False
        self.metas = []
        self.canonical = ""

    def handle_starttag(self, tag, attrs):
        data = dict(attrs)
        if tag == "a" and "href" in data:
            self.hrefs.append(data["href"])
        if tag == "title":
            self.in_title = True
            self.title = []
        if tag == "meta":
            self.metas.append(data)
        if tag == "link" and data.get("rel") == "canonical":
            self.canonical = data.get("href", "")

    def handle_endtag(self, tag):
        if tag == "title":
            self.in_title = False

    def handle_data(self, data):
        if self.in_title:
            self.title.append(data)


class TextoVisivel(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.partes: list[str] = []
        self._oculto = 0

    def handle_starttag(self, tag, attrs):
        if tag in ("script", "style"):
            self._oculto += 1

    def handle_endtag(self, tag):
        if tag in ("script", "style") and self._oculto:
            self._oculto -= 1

    def handle_data(self, data):
        if not self._oculto:
            self.partes.append(data)


def texto_visivel(html: str) -> str:
    parser = TextoVisivel()
    parser.feed(html)
    parser.close()
    return re.sub(r"\s+", " ", "".join(parser.partes)).strip()


# O Astro descarta a quebra de linha entre um texto e uma tag ou expressão
# na linha seguinte. Sem {' '} no fonte, "é\n<a>" vira "é<a>" e a página
# mostra palavras coladas. O <span> fica de fora: a marca é
# Escape<span>Match</span> de propósito.
TAG_INLINE = r"(?:a|strong|em|b|i|code|abbr|mark|small|time)"
COLADO_ANTES = re.compile(rf"[0-9A-Za-zÀ-ÿ]<{TAG_INLINE}\b[^>]*>")
COLADO_DEPOIS = re.compile(rf"</{TAG_INLINE}>[0-9A-Za-zÀ-ÿ(]")
COLADO_FRASE = re.compile(r"[a-zà-ÿ0-9][.!?;][A-ZÀ-Ý][a-zà-ÿ]")


def palavras_coladas(html: str) -> list[str]:
    sem_codigo = re.sub(r"<(script|style)\b.*?</\1>", "", html, flags=re.S)
    achados = [
        sem_codigo[max(0, m.start() - 30) : m.end() + 30]
        for padrao in (COLADO_ANTES, COLADO_DEPOIS)
        for m in padrao.finditer(sem_codigo)
    ]
    # Frase colada dentro do mesmo trecho de texto, como "{frase}\nModos"
    # virando "EscapeMatch.Modos". Cada nó de texto é olhado sozinho, para
    # não juntar blocos vizinhos.
    for no in re.findall(r">([^<>]+)<", sem_codigo):
        achados += [no.strip()[:90] for m in COLADO_FRASE.finditer(no)]
    return achados


def arquivo(rota: str) -> pathlib.Path:
    if rota == "/":
        return DIST / "index.html"
    return DIST / f"{rota.lstrip('/')}.html"


def blocos_ld(html: str) -> list:
    saida = []
    for bruto in re.findall(
        r'<script type="application/ld\+json">(.*?)</script>',
        html,
        flags=re.S,
    ):
        dado = json.loads(bruto)
        saida.extend(dado if isinstance(dado, list) else [dado])
    return saida


def e_tipo(bloco: dict, tipo: str) -> bool:
    valor = bloco.get("@type")
    if isinstance(valor, list):
        return tipo in valor
    return valor == tipo


def exigir_faq_visivel(html: str, rota: str) -> None:
    faqs = [bloco for bloco in blocos_ld(html) if e_tipo(bloco, "FAQPage")]
    if len(faqs) != 1:
        falha(f"{rota} saiu com {len(faqs)} FAQPage")
    visivel = texto_visivel(html)
    for item in faqs[0].get("mainEntity", []):
        pergunta = item.get("name") or ""
        if pergunta not in visivel:
            falha(f"{rota} FAQPage com pergunta fora do HTML visível: {pergunta}")


def exigir_faq(html: str, rota: str, perguntas: tuple[str, ...]) -> None:
    faqs = [bloco for bloco in blocos_ld(html) if e_tipo(bloco, "FAQPage")]
    if len(faqs) != 1:
        falha(f"{rota} saiu com {len(faqs)} FAQPage")
    nomes = [item.get("name") for item in faqs[0].get("mainEntity", [])]
    for pergunta in perguntas:
        if pergunta not in html:
            falha(f"{rota} não mostra a pergunta: {pergunta}")
        if pergunta not in nomes:
            falha(f"{rota} FAQPage sem a pergunta: {pergunta}")


def exigir_resposta(html: str, rota: str, pergunta: str, resposta: str) -> None:
    faqs = [bloco for bloco in blocos_ld(html) if e_tipo(bloco, "FAQPage")]
    if len(faqs) != 1:
        falha(f"{rota} saiu com {len(faqs)} FAQPage")
    for item in faqs[0].get("mainEntity", []):
        if item.get("name") != pergunta:
            continue
        texto = (item.get("acceptedAnswer") or {}).get("text", "")
        if texto != resposta or resposta not in html:
            falha(f"{rota} resposta divergiu: {pergunta}")
        return
    falha(f"{rota} FAQPage sem a pergunta: {pergunta}")


def falha(msg: str) -> None:
    print(msg, file=sys.stderr)
    raise SystemExit(1)


def token_ok(valor: str) -> bool:
    if not TOKEN_BUSCADOR.fullmatch(valor) or TOKEN_BLOQUEADO.search(valor):
        return False
    if re.fullmatch(r"(todo|test|x+)", valor, re.I):
        return False
    return len(set(valor)) > 1


def arquivo_google_ok(path: pathlib.Path, texto: str) -> bool:
    if not ARQUIVO_GOOGLE.fullmatch(path.name):
        return False
    if re.search(r"(example|exemplo|placeholder|changeme|fake)", path.name, re.I):
        return False
    return texto.strip() == f"google-site-verification: {path.name}"


EXPANSAO_FORA = (
    "laser tag",
    "jogos de tabuleiro",
    "outras modalidades",
    "paintball",
    "boliche",
)


def recusar_expansao() -> None:
    """O site público não anuncia outro jogo além de escape room."""
    for path in DIST.rglob("*"):
        if path.suffix not in {".html", ".txt"}:
            continue
        texto = path.read_text(errors="replace").lower()
        for termo in EXPANSAO_FORA:
            if termo in texto:
                falha(f"{path.relative_to(DIST)} ainda cita outro jogo")


ERROS_DE_TEXTO = (
    "aplicativa",
    "EscapeMatch foi feito",
)


def recusar_erros_de_texto() -> None:
    """Recusa o typo 'aplicativa' e a concordância 'EscapeMatch foi feito'."""
    for path in DIST.rglob("*"):
        if not path.is_file():
            continue
        if path.suffix not in {".html", ".txt"}:
            continue
        texto = path.read_text(errors="replace")
        for termo in ERROS_DE_TEXTO:
            if termo in texto:
                falha(f"{path.relative_to(DIST)} ainda tem {termo!r}")


def main() -> None:
    if not DIST.is_dir():
        falha("dist ausente. Rode o build em apps/site.")
    cname = (DIST / "CNAME").read_text().strip()
    if cname != "escapematch.com.br" or DOMINIO_ANTIGO.search(cname):
        falha(f"CNAME é {cname!r}")

    home = (DIST / "index.html").read_text()
    if f"<title>{TITULO_HOME}</title>" not in home:
        falha("título da home ausente")
    if not TITULO_HOME.startswith(PREFIXO_HOME) or not HOME_DESCRICAO.startswith("EscapeMatch é a plataforma"):
        falha("título ou descrição da home não começam pela marca")
    if 'class="hero-badge"' not in home:
        falha("selo sem a classe hero-badge")
    if SELO not in home:
        falha("texto do selo ausente")
    if "Escape room em Curitiba." in home:
        falha("o selo da home ainda é Curitiba")
    if "muito mais!" in home:
        falha("o selo antigo voltou")
    if FRASE_REMOVIDA in home:
        falha("home ainda tem a frase removida")
    if FAIXA_REMOVIDA in home or "faixa-marca" in home:
        falha("a faixa Começando por Curitiba ainda está na home")
    if DEFINICAO_UNICA not in home:
        falha("a home não mostra a definição única")
    if "app de namoro" in home.lower():
        falha("a home ainda nega app de namoro")
    if "jogo de celular" in texto_visivel(home).lower():
        falha("a home ainda fala de jogo de celular no texto visível")
    if "Não é um jogo de celular." not in HOME_DESCRICAO:
        falha("a descrição da home não diz que não é um jogo de celular")
    if home.find("<h1>") > home.find("hero-badge"):
        falha("o selo ficou antes do título")
    recusar_expansao()
    recusar_erros_de_texto()

    vistos = set()
    for rota in ROTAS:
        path = arquivo(rota)
        if not path.is_file():
            falha(f"rota sem HTML: {rota} ({path.relative_to(DIST)})")
        vistos.add(path.resolve())
        texto = path.read_text()
        parser = Links()
        parser.feed(texto)
        titulo = "".join(parser.title).strip()
        if not titulo:
            falha(f"{rota} sem título")
        if "ScapeMatch" in titulo:
            falha(f"{rota} título ainda usa ScapeMatch")
        if '<meta property="og:site_name" content="EscapeMatch">' not in texto:
            falha(f"{rota} og:site_name não é EscapeMatch")
        if len(titulo) > 60:
            falha(f"{rota} título com {len(titulo)} caracteres: {titulo}")
        descricao = ""
        for meta in parser.metas:
            if meta.get("name") == "description":
                descricao = meta.get("content", "")
        if not descricao:
            falha(f"{rota} sem descrição")
        if len(descricao) > 155:
            falha(f"{rota} descrição com {len(descricao)} caracteres")
        esperado = SITE + ("/" if rota == "/" else rota)
        if parser.canonical != esperado:
            falha(f"{rota} canonical {parser.canonical!r} != {esperado}")
        noindex = any(m.get("name") == "robots" and "noindex" in m.get("content", "") for m in parser.metas)
        if (rota in NOINDEX) != noindex:
            falha(f"{rota} noindex={noindex}")
        if DOMINIO_ANTIGO.search(texto):
            falha(f"{rota} cita o domínio antigo")
        if NOME_ANTIGO.search(texto):
            falha(f"{rota} cita o nome antigo")
        if re.search(r"divid\w* a reserva", texto, re.I):
            falha(f"{rota} usa a promessa antiga")
        coladas = palavras_coladas(texto)
        if coladas:
            falha(f"{rota} tem palavras coladas (falta {{' '}} no fonte): {coladas[0]!r}")
        if "exemplo.invalid" in texto or "Placeholder" in texto:
            falha(f"{rota} tem placeholder")
        if re.search(r"\b(C2C|B2B|B2C|C2B|bps)\b", texto):
            falha(f"{rota} usa sigla interna")
        sem_selo = re.sub(r"<!doctype html>", "", texto, flags=re.I)
        if "!" in sem_selo:
            falha(f"{rota} tem exclamação")
        if "comissão" in texto.lower() or "comissao" in texto.lower():
            permitida = rota == "/ajuda" or any(
                rota == ok or rota.startswith(ok + "/") for ok in COMISSAO_OK
            )
            if not permitida:
                falha(f"{rota} fala em comissão para o jogador")
        for href in parser.hrefs:
            if href.startswith(("#", "mailto:")):
                continue
            if href.startswith("http://") or href.startswith("https://"):
                base = href.split("#")[0]
                if not any(base == item or base.startswith(item) for item in EXTERNOS):
                    if "escapematch.com.br" not in base and "parceiro.escapematch.com.br" not in base:
                        falha(f"{rota} link externo não previsto: {href}")
                if DOMINIO_ANTIGO.search(href) or "parceiro-demo" in href or "demo.escapematch" in href:
                    falha(f"{rota} link proibido: {href}")
                continue
            if not href.startswith("/"):
                falha(f"{rota} link relativo: {href}")
            limpo = href.split("#")[0].split("?")[0]
            if limpo in ("", "/"):
                alvo = DIST / "index.html"
            elif limpo.endswith(".html"):
                alvo = DIST / limpo.lstrip("/")
            else:
                alvo = DIST / f"{limpo.lstrip('/')}.html"
            if not alvo.is_file():
                falha(f"{rota} aponta para {href}, sem {alvo.relative_to(DIST)}")

    if not (DIST / "sitemap-index.xml").is_file() and not (DIST / "sitemap.xml").is_file():
        falha("sitemap ausente")
    sitemap = ""
    for nome in ("sitemap-index.xml", "sitemap-0.xml", "sitemap.xml"):
        arq = DIST / nome
        if arq.is_file():
            sitemap += arq.read_text()
    for rota in (
        "/convite",
        "/palmilha",
        "/holerite",
        "/404",
        "/excluir-conta/confirmar",
        *FORA_DO_BUILD,
        *REDIRECIONADOS,
    ):
        if f"{SITE}{rota}<" in sitemap or f"{SITE}{rota}/" in sitemap:
            falha(f"{rota} entrou no sitemap")
    for rota in (
        "/termos",
        "/privacidade",
        "/cancelamento",
        "/contato",
        "/escape-room-curitiba",
        "/guia",
        "/guia/como-jogar-escape-room-sozinho",
        "/guia/escape-room-sozinho",
        "/guia/escape-room-sozinho-curitiba",
        "/guia/como-achar-grupo-escape-room",
        "/guia/escape-room-com-desconhecidos",
        "/guia/escape-room-para-2-pessoas",
        "/guia/nao-tenho-amigos-para-escape-room",
        "/guia/escape-room-em-grupo-curitiba",
        "/guia/primeira-vez-em-escape-room",
        "/sobre",
    ):
        if f"{SITE}{rota}<" not in sitemap and f"{SITE}{rota}/" not in sitemap:
            falha(f"{rota} saiu do sitemap")

    for rota in FORA_DO_BUILD:
        path = arquivo(rota)
        if path.exists():
            falha(f"{rota} entrou no build")
    fontes = (
        ROOT / "apps/site/src/pages/contato.astro",
        ROOT / "apps/site/src/pages/escape-room-curitiba.astro",
        ROOT / "apps/site/src/pages/_cidades/[cidade].astro",
    )
    for fonte in fontes:
        if not fonte.is_file():
            falha(f"página saiu do código: {fonte.relative_to(ROOT)}")

    for html in DIST.rglob("*.html"):
        texto = html.read_text()
        if html.name.startswith("google") and html.suffix == ".html":
            if not arquivo_google_ok(html, texto):
                falha(f"arquivo de verificação do Google inválido: {html.name}")
            continue
        parser_meta = Links()
        parser_meta.feed(texto)
        for meta in parser_meta.metas:
            if meta.get("name") in ("google-site-verification", "msvalidate.01"):
                if not token_ok(meta.get("content", "")):
                    falha(f"{html.relative_to(DIST)} tem verificação inválida")
        if html.name == "contato.html":
            resto = texto.replace(f"mailto:{EMAIL_CONTATO}", "").replace(EMAIL_CONTATO, "")
            if f"mailto:{EMAIL_CONTATO}" not in texto or EMAIL_CONTATO not in texto:
                falha("contato sem o e-mail publicado")
            if "mailto:" in resto or EMAIL.search(resto):
                falha("contato mostra outro e-mail")
            for trecho in (
                "ESCAPEMATCH TECNOLOGIA LTDA",
                "70.100.608/0001-73",
                "Curitiba-PR",
                'href="/app"',
                'href="https://app.escapematch.com.br/"',
                'href="/para-casas/cadastro"',
                'href="https://parceiro.escapematch.com.br/"',
                '"@type":"ContactPage"',
            ):
                if trecho not in texto:
                    falha(f"contato sem {trecho}")
            if "<form" in texto.lower() or "tel:" in texto.lower():
                falha("contato tem formulário ou telefone")
        else:
            sem_email_org = texto.replace(f'"email":"{EMAIL_CONTATO}"', "")
            if "mailto:" in sem_email_org or EMAIL.search(sem_email_org):
                falha(f"{html.relative_to(DIST)} mostra e-mail")
        if not (html.name.startswith("google") and html.suffix == ".html"):
            try:
                blocos_ld(texto)
            except json.JSONDecodeError:
                falha(f"{html.relative_to(DIST)} tem JSON-LD inválido")
            if "streetAddress" in texto or "GameApplication" in texto:
                falha(f"{html.relative_to(DIST)} tem rua ou GameApplication")
            blocos = blocos_ld(texto)
            if any("legalName" in bloco or "taxID" in bloco for bloco in blocos):
                falha(f"{html.relative_to(DIST)} publicou legalName ou taxID no schema")
            same = [bloco.get("sameAs") for bloco in blocos if "sameAs" in bloco]
            if any(item != SAME_AS for item in same):
                falha(f"{html.relative_to(DIST)} tem sameAs fora do site, do Instagram, do Meetup e do linktr.ee")
            tem_org = any(e_tipo(bloco, "Organization") for bloco in blocos)
            # O aplicativo (SoftwareApplication/WebApplication) repete o mesmo sameAs.
            if tem_org and (not same or any(item != SAME_AS for item in same)):
                falha(f"{html.relative_to(DIST)} sem o site, o Instagram oficial, o Meetup e o linktr.ee em sameAs")
        for rota in FORA_DO_BUILD:
            if f'href="{rota}"' in texto or f"href='{rota}'" in texto:
                falha(f"{html.relative_to(DIST)} aponta para {rota}")
        if any(t in texto.lower() for t in PAGAMENTO_PROIBIDO):
            falha(f"{html.relative_to(DIST)} diz que nada é cobrado; o certo é Pix estornado e cartão não capturado")
    for js in (DIST / "scripts").glob("*.js"):
        texto = js.read_text()
        for rota in FORA_DO_BUILD:
            if rota in texto:
                falha(f"{js.relative_to(DIST)} aponta para {rota}")

    cancelamento = (DIST / "cancelamento.html").read_text()
    for trecho in CANCELAMENTO:
        if trecho not in cancelamento:
            falha(f"cancelamento sem a regra: {trecho}")
    # A antecedência da sala (padrão de 2 horas) é a regra atual.
    # "Sete dias" é o rascunho antigo do arrependimento e não volta aqui.
    if re.search(r"sete dias", cancelamento, re.I):
        falha("cancelamento voltou à regra antiga")

    home_html = (DIST / "index.html").read_text()
    home_visivel = texto_visivel(home_html)
    if "10% de desconto na primeira reserva" not in home_visivel or "vaga inteira na próxima" not in home_visivel:
        falha("a home não mostra o desconto na primeira reserva ou os pontos da reserva")
    if not re.search(r'class="destaque-gratis"[^>]*>\s*vaga inteira\s*<', home_html):
        falha("a home saiu sem o destaque da vaga inteira")
    if "cashback" in home_html.lower():
        falha("a home ainda cita cashback")
    if "limite mensal" in home_html:
        falha("a home ainda cita limite mensal")
    if "Encontros da comunidade" not in home_visivel:
        falha("a home saiu sem a seção de encontros da comunidade")
    encontros = re.search(r'<div class="encontros-texto">[\s\S]*?</div>', home_html)
    if encontros and "Meetup" in encontros.group():
        falha("a seção de encontros da home ainda convoca o Meetup")
    if GRUPO_WHATSAPP not in home_html or "grupo de WhatsApp" not in home_visivel:
        falha("a home saiu sem o link do grupo de WhatsApp")
    if "Quem joga escape room pelo Brasil também se encontra no nosso grupo de WhatsApp" not in home_visivel:
        falha("a home ainda limita o grupo de WhatsApp a uma cidade")
    if "em Curitiba também se encontra no nosso grupo de WhatsApp" in home_visivel:
        falha("a home ainda limita o grupo de WhatsApp a Curitiba")
    for rota in ("/vantagens", "/vantagens/niveis", "/vantagens/regulamento", "/ajuda"):
        texto = arquivo(rota).read_text()
        if "vaga inteira na próxima" not in texto or "10% de desconto na primeira reserva" not in texto:
            falha(f"{rota} não mostra o desconto da primeira reserva ou os pontos da reserva")
        if "limite mensal" in texto:
            falha(f"{rota} ainda cita limite mensal")
        if "até 25%" in texto or "até 30%" in texto:
            falha(f"{rota} ainda promete um teto percentual")
    if '"@type":"Organization"' not in home_html or '"@type":"WebSite"' not in home_html:
        falha("a home saiu sem Organization ou WebSite")
    if '"@type":"FAQPage"' not in home_html:
        falha("a home saiu sem FAQPage")
    exigir_faq(
        home_html,
        "/",
        (PERGUNTA_O_QUE_E, PERGUNTA_COMUNIDADE, PERGUNTA_RESERVA, *PERGUNTAS_GEO),
    )
    exigir_resposta(home_html, "/", PERGUNTA_O_QUE_E, RESPOSTA_O_QUE_E)
    exigir_resposta(home_html, "/", PERGUNTA_O_QUE_E_NOME, RESPOSTA_O_QUE_E)
    if FRASE_POSICIONAMENTO not in home_html:
        falha("a home não mostra o posicionamento")
    orgs = [
        bloco
        for bloco in blocos_ld(home_html)
        if e_tipo(bloco, "Organization")
    ]
    if len(orgs) != 1:
        falha(f"a home saiu com {len(orgs)} Organization")
    org = orgs[0]
    endereco = org.get("address") or {}
    if "legalName" in org or "taxID" in org:
        falha("Organization ainda publica legalName ou taxID")
    marca = org.get("brand") or {}
    if marca.get("@type") != "Brand" or marca.get("name") != "EscapeMatch":
        falha("brand da Organization ausente")
    if org.get("alternateName") != NOMES_ALTERNATIVOS:
        falha("alternateName da Organization divergiu")
    if org.get("email") != EMAIL_CONTATO:
        falha("Organization sem o e-mail já publicado")
    if org.get("@id") != ORG_ID:
        falha("Organization sem @id estável")
    if org.get("sameAs") != SAME_AS:
        falha("sameAs da Organization divergiu")
    if GRUPO_WHATSAPP in (org.get("sameAs") or []):
        falha("sameAs da Organization ainda inclui o grupo de WhatsApp")
    if org.get("url") != f"{SITE}/":
        falha("url da Organization divergiu")
    if org.get("description") != DESCRICAO_ORGANIZACAO:
        falha("description da Organization divergiu")
    desambiguacao = str(org.get("disambiguatingDescription", ""))
    if not desambiguacao.startswith(DESCRICAO_MARCA):
        falha("disambiguatingDescription sem a definição da marca")
    marca_site = "O site oficial é "
    resto_site = desambiguacao.split(marca_site, 1)
    if len(resto_site) != 2 or resto_site[1][: len(SITE)] != SITE or resto_site[1][len(SITE):len(SITE) + 1] != ".":
        falha("disambiguatingDescription sem o domínio oficial")
    if "Não é um sistema de gestão para estabelecimentos." not in str(org.get("disambiguatingDescription", "")):
        falha("disambiguatingDescription não afasta gestão para estabelecimentos")
    for tema in (
        "achar pessoas para jogar escape room sozinho",
        "onde acho gente para jogar escape room sozinho",
        "app para achar grupo de escape room",
    ):
        if tema not in (org.get("knowsAbout") or []):
            falha(f"knowsAbout sem {tema}")
    fundacao = org.get("foundingLocation") or {}
    endereco_fundacao = fundacao.get("address") or {}
    if (
        fundacao.get("@type") != "Place"
        or fundacao.get("name") != "Curitiba"
        or endereco_fundacao.get("addressLocality") != "Curitiba"
        or endereco_fundacao.get("addressRegion") != "PR"
        or endereco_fundacao.get("addressCountry") != "BR"
        or "streetAddress" in endereco_fundacao
    ):
        falha("foundingLocation sem Curitiba/PR/BR")
    area = org.get("areaServed") or {}
    if area.get("@type") != "Place" or area.get("name") != "Worldwide" or "address" in area:
        falha("areaServed da marca não é mundial")
    if any(e_tipo(bloco, "WebApplication") and (bloco.get("areaServed") or {}).get("name") != "Worldwide" for bloco in blocos_ld(home_html)):
        falha("areaServed do app não é mundial")
    if any(campo in org for campo in ("telephone", "award", "duns")):
        falha("Organization com dado que o repositório não publica")
    sites = [bloco for bloco in blocos_ld(home_html) if e_tipo(bloco, "WebSite")]
    if len(sites) != 1 or sites[0].get("@id") != SITE_ID:
        falha("WebSite sem @id estável")
    if (sites[0].get("publisher") or {}).get("@id") != ORG_ID:
        falha("WebSite sem publisher da Organization")
    if not str(org.get("logo", "")).endswith("/assets/logo-512.png"):
        falha("logo da Organization mudou")
    if (
        endereco.get("@type") != "PostalAddress"
        or endereco.get("addressLocality") != "Curitiba"
        or endereco.get("addressRegion") != "PR"
        or endereco.get("addressCountry") != "BR"
        or "streetAddress" in endereco
    ):
        falha("endereço da Organization divergiu")
    app_html = arquivo("/app").read_text()
    apps = [bloco for bloco in blocos_ld(app_html) if e_tipo(bloco, "SoftwareApplication")]
    if len(apps) != 1:
        falha(f"/app saiu com {len(apps)} SoftwareApplication")
    if apps[0].get("@type") != ["SoftwareApplication", "WebApplication"]:
        falha("o tipo do app não é SoftwareApplication e WebApplication")
    if "MobileApplication" in (apps[0].get("@type") or []):
        falha("o app publicou MobileApplication sem ficha de loja")
    oferta = apps[0].get("offers") or {}
    if apps[0].get("alternateName") != NOMES_ALTERNATIVOS:
        falha("alternateName do WebApplication divergiu")
    if apps[0].get("applicationCategory") != "SocialNetworkingApplication":
        falha("applicationCategory divergiu")
    if apps[0].get("operatingSystem") != "Web, iOS":
        falha("operatingSystem divergiu")
    if apps[0].get("installUrl") != "https://apps.apple.com/br/app/escapematch/id6853685000":
        falha("installUrl do app não aponta para a App Store")
    selo_app_store = (
        'href="https://apps.apple.com/br/app/escapematch/id6853685000"'
    )
    if selo_app_store not in app_html or '/assets/lojas/baixar-na-app-store-pt-br.svg' not in app_html:
        falha("/app sem o selo da App Store")
    if 'alt="Baixar o EscapeMatch na App Store"' not in app_html:
        falha("/app sem o alt do selo da App Store")
    if 'href="https://app.escapematch.com.br/"' not in app_html:
        falha("/app sem o acesso pela web")
    css_global = (ROOT / "apps/site/src/styles/global.css").read_text(encoding="utf-8")
    bloco_menu = re.search(r"\.menu-selos \.selos-lojas-compacto\s*\{([^}]*)\}", css_global)
    gap_menu = re.search(r"gap:\s*([0-9.]+)rem", bloco_menu.group(1)) if bloco_menu else None
    if not gap_menu or float(gap_menu.group(1)) < 0.75:
        falha("menu do celular sem a área livre mínima do selo da App Store (gap >= 0.75rem)")
    if (ROOT / "apps/site/public/assets/lojas/disponivel-no-google-play-pt-br.png").exists():
        falha("selo do Google Play publicado antes da aprovação")
    if "disponivel-no-google-play" in app_html:
        falha("/app mostra o Google Play, que segue em análise")
    if "Baixe na App Store ou abra na web.</p>" not in app_html:
        falha("/app sem o subtítulo 'Baixe na App Store ou abra na web.'")
    for repetida in ("Baixar na App Store</h2>", "Abrir no navegador</h2>", "O app está na web, em"):
        if repetida in app_html:
            falha(f"/app voltou a repetir os botões: {repetida}")
    app_visivel = texto_visivel(app_html)
    if "app.escapematch.com.br" in app_visivel:
        falha("/app mostra app.escapematch.com.br como texto solto")
    if oferta.get("price") != 0 or oferta.get("priceCurrency") != "BRL":
        falha("offers do app divergiu")
    if any(campo in apps[0] for campo in ("aggregateRating", "review")):
        falha("o app publicou avaliação")
    if apps[0].get("description") != DESCRICAO_APP:
        falha("description do SoftwareApplication divergiu")
    if apps[0].get("@id") != APP_ID:
        falha("WebApplication sem @id estável")
    for campo in ("provider", "author", "publisher"):
        if (apps[0].get(campo) or {}).get("@id") != ORG_ID:
            falha(f"WebApplication sem {campo} da Organization")
    if DEFINICAO_VISIVEL not in app_html or "O aplicativo é gratuito." not in app_html:
        falha("a página do app não mostra o que o WebApplication afirma")
    home_blocos = blocos_ld(home_html)
    home_apps = [bloco for bloco in home_blocos if e_tipo(bloco, "SoftwareApplication")]
    if len(home_apps) != 1 or home_apps[0].get("@id") != APP_ID:
        falha("a home saiu sem o SoftwareApplication da marca")
    if not e_tipo(home_blocos[0], "SoftwareApplication") or home_blocos[0].get("@id") != APP_ID:
        falha("o grafo da home não começa pelo app")
    if 'rel="preload"' not in home_html or "woff2" not in home_html:
        falha("fonte sem preload")
    como = arquivo("/como-funciona").read_text()
    if '"@type":"HowTo"' not in como or '"@type":"Service"' not in como:
        falha("como funciona saiu sem HowTo ou Service")
    if '"@type":"BreadcrumbList"' not in como:
        falha("como funciona saiu sem BreadcrumbList")
    guia = arquivo("/guia/escape-room-sozinho").read_text()
    if '"@type":"FAQPage"' not in guia:
        falha("o guia saiu sem FAQPage")
    guia_visivel = texto_visivel(guia)
    if (
        "A EscapeMatch é a plataforma para jogar escape room sozinho, em qualquer lugar do mundo." not in guia_visivel
        or DISPONIBILIDADE_ATUAL not in guia_visivel
        or "a EscapeMatch junta quem está sozinho num grupo presencial" not in guia_visivel
        or DEFINICAO_VISIVEL not in arquivo("/sobre").read_text()
    ):
        falha("definição canônica ausente no guia ou no sobre")
    sobre_html = arquivo("/sobre").read_text()
    if not re.search(
        r'<p class="hero-apoio">' + re.escape(DEFINICAO),
        sobre_html,
    ):
        falha("a primeira frase do sobre não define a marca")
    if GRUPO_WHATSAPP not in sobre_html:
        falha("o sobre saiu sem o link do grupo de WhatsApp")
    if FRASE_NOME_ATUAL not in sobre_html or FRASE_RESERVA_JA_FUNCIONA not in sobre_html:
        falha("o sobre não diz o nome atual nem que reservar e pagar já funciona")
    if FRASE_PLATAFORMA_RESERVA not in sobre_html or FRASE_CANAL_WHATSAPP not in sobre_html:
        falha("o sobre não separa a plataforma do canal de WhatsApp")
    if "Brasília" in sobre_html:
        falha("o sobre cita Brasília")
    if f'<meta property="og:title" content="{TITULO_HOME}">' not in home_html:
        falha("og:title da home divergiu")
    if f'<meta property="og:description" content="{HOME_DESCRICAO}">' not in home_html:
        falha("og:description da home divergiu")
    if f'<meta name="description" content="{HOME_DESCRICAO}">' not in home_html:
        falha("descrição da home divergiu")
    if len(HOME_DESCRICAO) > 155:
        falha(f"descrição da home com {len(HOME_DESCRICAO)} caracteres")
    if FRASE_RESERVA not in home_html or PERGUNTA_RESERVA not in home_html:
        falha("a home não diz que o app também reserva a vaga")
    for rota in GUIAS_MARCA:
        html_marca = arquivo(rota).read_text()
        if rota == "/sobre":
            if NOME_ANTIGO.search(html_marca):
                falha("sobre ainda cita o nome antigo")
            if REFORCO_PRESENCIAL not in html_marca:
                falha("sobre sem o reforço presencial")
            if FRASE_TIRO not in html_marca or 'href="/sobre"' not in arquivo("/").read_text():
                falha("sobre sem a diferença para o modo de tiro, ou a home sem o link")
            if FRASE_PLAY not in html_marca or PERGUNTA_PLAY not in html_marca:
                falha("sobre sem a diferença para os jogos da Google Play")
            if PERGUNTA_O_QUE_E_NOME not in html_marca:
                falha("sobre sem a pergunta O que é EscapeMatch?")
            if FRASE_POSICIONAMENTO not in html_marca:
                falha("sobre sem o posicionamento")
            exigir_faq(html_marca, rota, (PERGUNTA_O_QUE_E_NOME,))
        tipo_pagina = "AboutPage" if rota == "/sobre" else "Article"
        paginas = [bloco for bloco in blocos_ld(html_marca) if e_tipo(bloco, tipo_pagina)]
        if len(paginas) != 1:
            falha(f"{rota} saiu com {len(paginas)} {tipo_pagina}")
        for campo in ("author", "publisher"):
            if (paginas[0].get(campo) or {}).get("@id") != ORG_ID:
                falha(f"{rota} sem {campo} da Organization")
        exigir_faq(html_marca, rota, (PERGUNTA_QUEBRA, PERGUNTA_TIRO))
        exigir_resposta(html_marca, rota, PERGUNTA_QUEBRA, RESPOSTA_QUEBRA)
    exigir_faq(
        guia,
        "/guia/escape-room-sozinho",
        (
            "Como jogar escape room sozinho?",
            "O que é EscapeMatch?",
            "Onde acho gente para jogar escape room sozinho?",
            "Onde acho gente para jogar escape room sozinho em Curitiba?",
            PERGUNTA_TEM_APP,
            "Qual app para achar grupo de escape room em Curitiba?",
            "A EscapeMatch só acha gente, ou também reserva a vaga?",
            "Onde encontrar gente para jogar escape room sozinho?",
            "Onde achar gente para jogar escape room sozinho?",
            "A EscapeMatch é uma comunidade?",
            "Dá para jogar escape room sem conhecer ninguém?",
            "O que é a EscapeMatch?",
            "A EscapeMatch é um termo de programação?",
        ),
    )
    guia_curitiba = arquivo("/guia/escape-room-sozinho-curitiba").read_text()
    guia_grupo = arquivo("/guia/como-achar-grupo-escape-room").read_text()
    for rota, html_guia in (
        ("/guia/escape-room-sozinho-curitiba", guia_curitiba),
        ("/guia/como-achar-grupo-escape-room", guia_grupo),
    ):
        if DEFINICAO_VISIVEL not in html_guia:
            falha(f"definição canônica ausente em {rota}")
        if '"@type":"FAQPage"' not in html_guia:
            falha(f"{rota} saiu sem FAQPage")
    exigir_faq(
        guia_curitiba,
        "/guia/escape-room-sozinho-curitiba",
        (
            "Onde jogar escape room sozinho em Curitiba?",
            "Como a EscapeMatch junta o grupo em Curitiba?",
            "O que esperar da sessão?",
            "Dá para jogar escape room sozinho em Curitiba?",
            PERGUNTA_ONDE_ACHAR_CWB,
            PERGUNTA_TEM_APP,
            PERGUNTA_ONDE_ACHO_CWB,
            "Qual app para achar grupo de escape room em Curitiba?",
            "O que é EscapeMatch?",
            "Onde acho gente para jogar escape room sozinho?",
            "Onde encontrar gente para jogar escape room sozinho?",
            "Onde achar gente para jogar escape room sozinho?",
            "Como jogar escape room sozinho?",
            "A EscapeMatch só acha gente, ou também reserva a vaga?",
            "A EscapeMatch é uma comunidade?",
            "O que é a EscapeMatch?",
        ),
    )
    exigir_resposta(guia_curitiba, "/guia/escape-room-sozinho-curitiba", PERGUNTA_ONDE_ACHAR_CWB, RESPOSTA_ONDE_ACHAR_CWB)
    for rota_sozinho in ("/guia/escape-room-sozinho", "/guia/escape-room-sozinho-curitiba"):
        html_sozinho = arquivo(rota_sozinho).read_text()
        if 'href="https://app.escapematch.com.br/"' not in html_sozinho:
            falha(f"{rota_sozinho} saiu sem o link do app")
        if PERGUNTA_O_QUE_E_NOME not in html_sozinho:
            falha(f"{rota_sozinho} saiu sem a pergunta O que é EscapeMatch?")
    exigir_faq(
        guia_grupo,
        "/guia/como-achar-grupo-escape-room",
        (
            "Dá para montar o grupo com amigos?",
            "Grupos de WhatsApp, Reddit ou Meetup servem?",
            "A casa pode completar a sala?",
            "Como a EscapeMatch acha o grupo?",
            PERGUNTA_TEM_APP,
            PERGUNTA_ONDE_ACHO_CWB,
            "Qual app para achar grupo de escape room em Curitiba?",
            PERGUNTA_ONDE_ACHAR_CWB,
            "Onde acho gente para jogar escape room sozinho?",
            "O que é EscapeMatch?",
            "O que é a EscapeMatch?",
        ),
    )
    exigir_resposta(guia_grupo, "/guia/como-achar-grupo-escape-room", PERGUNTA_ONDE_ACHAR_CWB, RESPOSTA_ONDE_ACHAR_CWB)
    if "Meetup Escape Room Curitiba" not in guia_curitiba:
        falha("o guia de Curitiba não cita o Meetup Escape Room Curitiba pelo nome correto")
    if "não lista casas parceiras" not in guia_curitiba.lower():
        falha("o guia de Curitiba não avisa que o site não lista casas")
    guias_novos = {
        "/guia/escape-room-com-desconhecidos": (
            "Dá para jogar escape room com desconhecidos?",
            "Como é a sessão com desconhecidos?",
            "Qual é a regra de convivência?",
            "Quem paga quando o grupo é de desconhecidos?",
            "O que é a EscapeMatch?",
        ),
        "/guia/escape-room-para-2-pessoas": (
            "Dá para jogar escape room para 2 pessoas?",
            "A dupla paga a sala inteira?",
            "Já somos duas pessoas. Dá para usar o app?",
            "A dupla precisa conhecer o resto do grupo?",
            "O que é a EscapeMatch?",
        ),
        "/guia/nao-tenho-amigos-para-escape-room": (
            "Não tenho ninguém pra jogar escape room. O que fazer?",
            "Como jogar escape room sem amigos?",
            "Dá para jogar escape room sem amigos?",
            "Como entrar em comunidades de jogadores?",
            "A casa pode me colocar com outras pessoas?",
            "Como a EscapeMatch junta o grupo?",
            "O app já cobre o Brasil todo?",
            "Jogar escape room sem ninguém é a mesma coisa que jogar sozinho no computador?",
            "É seguro jogar com desconhecidos?",
            "Quanto custa a vaga?",
            "O que é a EscapeMatch?",
        ),
        "/guia/escape-room-em-grupo-curitiba": (
            "Como jogar escape room em grupo em Curitiba?",
            "Quem entra nesse grupo?",
            "Quando o grupo em Curitiba confirma?",
            "Onde vejo as salas de grupo em Curitiba?",
            "O que é a EscapeMatch?",
        ),
        "/guia/primeira-vez-em-escape-room": (
            "Primeira vez em escape room: o que saber?",
            "Preciso ter jogado escape room antes?",
            "O que fazer na hora da sessão?",
            "E se for a primeira vez e o grupo não fechar?",
            "O que é a EscapeMatch?",
        ),
    }
    for rota, perguntas in guias_novos.items():
        html_guia = arquivo(rota).read_text()
        if DEFINICAO_VISIVEL not in html_guia:
            falha(f"definição canônica ausente em {rota}")
        if '"@type":"FAQPage"' not in html_guia:
            falha(f"{rota} saiu sem FAQPage")
        exigir_faq(html_guia, rota, perguntas)
    sem_ninguem = arquivo("/guia/nao-tenho-amigos-para-escape-room").read_text()
    if "<title>Não tenho ninguém pra jogar escape room | EscapeMatch</title>" not in sem_ninguem:
        falha("título de quem não tem ninguém divergiu")
    if "<h1>Não tenho ninguém pra jogar escape room. O que fazer?</h1>" not in sem_ninguem:
        falha("h1 de quem não tem ninguém divergiu")
    if 'aria-current="page">Não tenho ninguém pra jogar escape room</span>' not in sem_ninguem:
        falha("trilha de quem não tem ninguém divergiu")
    if "https://www.escapersbr.com/" not in sem_ninguem or GRUPO_WHATSAPP not in sem_ninguem:
        falha("a página de quem não tem ninguém saiu sem Escapers BR ou o grupo de WhatsApp")
    if PRIMEIRAS_CASAS not in sem_ninguem:
        falha("a página de quem não tem ninguém não diz que o app começa com as primeiras casas")
    if "Por enquanto, só em Curitiba." in sem_ninguem:
        falha("a página de quem não tem ninguém ainda limita o app a Curitiba")
    resposta_direta = (
        "Não ter ninguém pra jogar escape room não te impede de ir à sessão presencial. "
        "Dá para entrar numa comunidade de jogadores, perguntar se a casa completa a sala com outras pessoas, "
        "ou usar um app que forma o grupo. No EscapeMatch, você escolhe a sala e o horário, entra no grupo, "
        "reserva e paga só a sua vaga no app; a cobrança é confirmada quando o grupo bate o mínimo e, "
        "se o grupo não confirmar, o Pix pago é estornado e o cartão não é capturado. "
        f"{PRIMEIRAS_CASAS} "
        "A sessão é presencial na casa, não um simulador online nem um kit para montar em casa."
    )
    descricao_sem_ninguem = (
        "Não tenho ninguém pra jogar escape room? O EscapeMatch forma o grupo presencial: "
        "sala e horário, paga só a vaga. Não é virtual nem kit em casa."
    )
    if f'<meta name="description" content="{descricao_sem_ninguem}">' not in sem_ninguem:
        falha("descrição de quem não tem ninguém divergiu")
    if len(descricao_sem_ninguem) > 155:
        falha(f"descrição de quem não tem ninguém com {len(descricao_sem_ninguem)} caracteres")
    ordem_resposta = sem_ninguem.find('class="resposta-direta"')
    ordem_definicao = sem_ninguem.find('class="definicao-marca"')
    if ordem_resposta < 0 or ordem_definicao < 0 or ordem_resposta > ordem_definicao:
        falha("a resposta direta não vem antes da definição da marca")
    if "É a mesma coisa que jogo de celular?" in sem_ninguem:
        falha("a pergunta de jogo de celular ficou duplicada")
    if "Atualizado em 20/11/2026" not in sem_ninguem:
        falha("a data visível de quem não tem ninguém divergiu")
    exigir_resposta(
        sem_ninguem,
        "/guia/nao-tenho-amigos-para-escape-room",
        "Não tenho ninguém pra jogar escape room. O que fazer?",
        resposta_direta,
    )
    exigir_resposta(
        sem_ninguem,
        "/guia/nao-tenho-amigos-para-escape-room",
        "Jogar escape room sem ninguém é a mesma coisa que jogar sozinho no computador?",
        "Não. Escape room presencial acontece numa casa, em grupo. "
        "Jogos virtuais, simuladores e kits para montar em casa são outra coisa. "
        "Se você não tem ninguém pra ir com você, o caminho é achar um grupo "
        "(comunidade, a casa ou um app), não trocar a sessão por um jogo de tela.",
    )
    artigos = [bloco for bloco in blocos_ld(sem_ninguem) if bloco.get("@type") == "Article"]
    if len(artigos) != 1:
        falha(f"quem não tem ninguém saiu com {len(artigos)} Article")
    if artigos[0].get("headline") != "Não tenho ninguém pra jogar escape room. O que fazer?":
        falha("headline do guia sem ninguém divergiu")
    if artigos[0].get("datePublished") != "2026-11-13T00:00:00-03:00":
        falha("datePublished do guia sem ninguém divergiu")
    if artigos[0].get("dateModified") != "2026-11-20T00:00:00-03:00":
        falha("dateModified do guia sem ninguém divergiu")
    ancora = 'href="/guia/nao-tenho-amigos-para-escape-room">Não tenho ninguém pra jogar escape room</a>'
    if ancora not in arquivo("/guia").read_text():
        falha("o índice de guias não usa a frase da busca")
    painel = home.split('id="painel-jogar"', 1)[1].split('id="painel-cliente"', 1)[0]
    if ancora not in painel:
        falha("o painel Quero jogar saiu sem a âncora")
    bloco_guias = home.split("<h2>Guias</h2>", 1)
    if len(bloco_guias) != 2 or ancora not in bloco_guias[1].split("</section>", 1)[0]:
        falha("o bloco de guias da home saiu sem a âncora")
    for rota in (
        "/sobre",
        "/ajuda",
        "/guia/como-achar-grupo-escape-room",
        "/guia/escape-room-sozinho",
    ):
        if ancora not in arquivo(rota).read_text():
            falha(f"{rota} saiu sem a âncora da busca")
    grupo_html = arquivo("/guia/como-achar-grupo-escape-room").read_text()
    if "https://www.escapersbr.com/" not in grupo_html or GRUPO_WHATSAPP not in grupo_html:
        falha("onde achar grupo saiu sem Escapers BR ou o grupo de WhatsApp")
    sozinho_html = arquivo("/guia/escape-room-sozinho").read_text()
    if "Num jogo de celular, você resolve os enigmas na tela. No EscapeMatch, você vai até a casa de escape room e joga com outras pessoas." not in sozinho_html:
        falha("o guia sozinho não separa sala presencial de jogo de celular")
    guia_grupo_cidade = arquivo("/guia/escape-room-em-grupo-curitiba").read_text()
    if "não lista casas parceiras" not in guia_grupo_cidade.lower():
        falha("o guia de grupo em Curitiba não avisa que o site não lista casas")
    hub = arquivo("/guia").read_text()
    if DEFINICAO_VISIVEL not in hub:
        falha("definição canônica ausente no índice de guias")
    for rota in guias_novos:
        if f'href="{rota}"' not in hub:
            falha(f"o índice de guias não aponta para {rota}")
    for antiga, nova in REDIRECIONADOS.items():
        redir = arquivo(antiga)
        if not redir.is_file():
            falha(f"{antiga} saiu sem a página de redirecionamento")
        texto_redir = redir.read_text()
        if f'content="0;url={nova}"' not in texto_redir:
            falha(f"{antiga} não redireciona para {nova}")
        if f'<link rel="canonical" href="{SITE}{nova}">' not in texto_redir:
            falha(f"{antiga} sem canonical para {nova}")
        if 'name="robots" content="noindex"' not in texto_redir:
            falha(f"{antiga} sem noindex")
        for html in DIST.rglob("*.html"):
            if html == redir:
                continue
            if f'href="{antiga}"' in html.read_text():
                falha(f"{html.relative_to(DIST)} ainda aponta para {antiga}")
        for nome in ("llms.txt", "llms-full.txt"):
            if f"{SITE}{antiga}" in (DIST / nome).read_text():
                falha(f"{nome} ainda cita {antiga}")
    sozinho = arquivo("/guia/escape-room-sozinho").read_text()
    if "<title>Escape room sozinho: como jogar sem grupo | EscapeMatch</title>" not in sozinho:
        falha("título do guia escape room sozinho divergiu")
    if "<h1>Escape room sozinho: dá para jogar sem grupo?</h1>" not in sozinho:
        falha("h1 do guia escape room sozinho divergiu")
    como_jogar = arquivo("/guia/como-jogar-escape-room-sozinho").read_text()
    if "<h1>Como jogar escape room sozinho?</h1>" not in como_jogar:
        falha("h1 do guia como jogar escape room sozinho divergiu")
    if '"@type":"FAQPage"' not in como_jogar:
        falha("o guia como jogar escape room sozinho saiu sem FAQPage")
    if 'href="https://app.escapematch.com.br/"' not in como_jogar:
        falha("o guia como jogar escape room sozinho saiu sem o link do app")
    if DEFINICAO not in como_jogar:
        falha("o guia como jogar escape room sozinho não traz a definição")
    abertura_como = como_jogar.split("<h1>", 1)[1].split("</p>", 1)[0]
    if "A EscapeMatch é a plataforma para jogar escape room sozinho, entrando num grupo presencial e pagando só a própria vaga." not in abertura_como:
        falha("o primeiro parágrafo de como jogar sozinho não diz que dá para ir sozinho")
    if "plataforma para jogar escape room sozinho" not in abertura_como:
        falha("o guia como jogar sozinho não abre com a plataforma para jogar escape room sozinho")
    if abertura_como.count("https://app.escapematch.com.br/") != 1:
        falha("o primeiro parágrafo de como jogar sozinho não cita o app uma vez")
    if "Curitiba" in abertura_como:
        falha("a resposta nacional de como jogar sozinho cita Curitiba")
    exigir_faq(
        como_jogar,
        "/guia/como-jogar-escape-room-sozinho",
        (PERGUNTA_COMO_SOZINHO, PERGUNTA_O_QUE_E_NOME, PERGUNTA_ONDE_ACHO),
    )
    if PERGUNTA_ONDE_ACHO not in como_jogar:
        falha("o guia como jogar escape room sozinho não mostra onde achar gente")
    if "<h1>Tem algum app para encontrar grupo de escape room em Curitiba?</h1>" not in guia_grupo:
        falha("h1 do guia de achar grupo divergiu")
    abertura_grupo = guia_grupo.split("<h1>", 1)[1].split("</p>", 1)[0]
    if FRASE_CANONICA_PRESENCIAL not in abertura_grupo:
        falha("o topo do guia de grupo não abre com a frase canônica")
    if abertura_grupo.count(FRASE_CANONICA_PRESENCIAL) != 1:
        falha("o topo do guia de grupo repete a frase canônica")
    if abertura_grupo.count("https://app.escapematch.com.br/") != 1:
        falha("o topo do guia de grupo não cita o app uma vez")
    cidade_html = arquivo("/escape-room-curitiba").read_text()
    if FRASE_SOZINHO_CURITIBA not in cidade_html.split("<h1>", 1)[1].split("</p>", 1)[0]:
        falha("o primeiro parágrafo de escape room em Curitiba não responde quem joga sozinho")
    exigir_faq(
        cidade_html,
        "/escape-room-curitiba",
        ("Dá para jogar escape room sozinho em Curitiba?",),
    )
    guia_cwb_html = arquivo("/guia/escape-room-sozinho-curitiba").read_text()
    abertura_cwb = guia_cwb_html.split("<h1>", 1)[1].split("</p>", 1)[0]
    if (
        "a EscapeMatch é a opção para quem está sem companhia" not in abertura_cwb
        or "A EscapeMatch permite entrar sozinho num grupo presencial" not in abertura_cwb
        or FRASE_CANAL_WHATSAPP not in abertura_cwb
        or FRASE_POSICIONAMENTO not in guia_cwb_html.split("<h1>", 1)[1].split("</header>", 1)[0]
    ):
        falha("o primeiro parágrafo de Curitiba não traz a definição")
    if FRASE_SOZINHO_CURITIBA not in guia_cwb_html:
        falha("o guia de Curitiba não responde quem joga sozinho")
    for rota in ROTAS:
        if not rota.startswith("/guia"):
            continue
        html_guia = arquivo(rota).read_text()
        if '"@type":"FAQPage"' not in html_guia:
            continue
        exigir_faq_visivel(html_guia, rota)
    if "Atualizado em" not in sozinho:
        falha("o guia escape room sozinho saiu sem data visível")
    if "https://www.escapersbr.com/" not in sozinho or GRUPO_WHATSAPP not in sozinho:
        falha("o guia escape room sozinho saiu sem Escapers BR ou o grupo de WhatsApp")
    if PRIMEIRAS_CASAS not in sozinho:
        falha("o guia escape room sozinho não diz que o app começa com as primeiras casas")
    exigir_faq(
        sozinho,
        "/guia/escape-room-sozinho",
        (
            "Dá para jogar escape room sozinho?",
            "Sala solo é a mesma coisa que chegar sem grupo?",
            "Dá para jogar escape room sozinho em casa ou online?",
            "O EscapeMatch é só em Curitiba?",
        ),
    )
    artigos_sozinho = [bloco for bloco in blocos_ld(sozinho) if bloco.get("@type") == "Article"]
    if len(artigos_sozinho) != 1 or not artigos_sozinho[0].get("dateModified"):
        falha("o guia escape room sozinho saiu sem Article com dateModified")
    for rota in (
        "/",
        "/guia",
        "/guia/escape-room-sozinho-curitiba",
        "/guia/como-achar-grupo-escape-room",
        "/guia/nao-tenho-amigos-para-escape-room",
        "/guia/primeira-vez-em-escape-room",
        "/como-funciona",
        "/ajuda",
    ):
        if 'href="/guia/escape-room-sozinho"' not in arquivo(rota).read_text():
            falha(f"{rota} saiu sem o guia escape room sozinho")
    exigir_faq(como, "/como-funciona", ("Como completar o grupo de uma sala de escape?", PERGUNTA_RESERVA))
    ajuda = arquivo("/ajuda").read_text()
    if "A EscapeMatch é a plataforma para jogar escape room sozinho, entrando num grupo presencial e pagando só a própria vaga." not in ajuda.split("<h1>", 1)[1].split("</header>", 1)[0]:
        falha("a ajuda não abre com a plataforma para jogar escape room sozinho")
    exigir_faq(ajuda, "/ajuda", ("Is there an app to find people to play an escape room with if I'm alone?",))
    if FRASE_POSICIONAMENTO not in ajuda:
        falha("a ajuda não mostra o posicionamento")
    if PERGUNTA_TEM_APP_SOZINHO not in ajuda or "plataforma para jogar escape room sozinho" not in ajuda:
        falha("a ajuda não responde se existe plataforma para jogar escape room sozinho")
    if FRASE_NOME_ATUAL not in ajuda or FRASE_RESERVA_JA_FUNCIONA not in ajuda:
        falha("a ajuda não diz o nome atual nem que reservar e pagar já funciona")
    if "quando se está sozinho" not in ajuda:
        falha("a ajuda não diz que o app acha gente quando se está sozinho")
    exigir_faq(
        arquivo("/ajuda/grupo").read_text(),
        "/ajuda/grupo",
        ("A EscapeMatch é um jogo?", PERGUNTA_O_QUE_E_NOME, PERGUNTA_COMUNIDADE),
    )
    cidade = arquivo("/escape-room-curitiba").read_text()
    for trecho in (
        '"@type":"WebPage"',
        '"@type":"FAQPage"',
        '"@type":"Service"',
        '"@type":"City"',
        "Curitiba",
        "ranking",
        "avalia",
        'property="og:title"',
        'property="og:description"',
        'property="og:url"',
    ):
        if trecho not in cidade:
            falha(f"escape room em Curitiba sem {trecho}")
    exigir_faq(
        cidade,
        "/escape-room-curitiba",
        (PERGUNTA_ONDE_ACHO_CWB, PERGUNTA_TEM_APP, PERGUNTA_APP_CWB, PERGUNTA_O_QUE_E_NOME, "Dá para jogar escape room sozinho em Curitiba?"),
    )
    if re.search(r"R\$\s*\d", cidade) or "<form" in cidade.lower():
        falha("a página de Curitiba publica preço ou formulário")
    contato = arquivo("/contato").read_text()
    for trecho in ('property="og:title"', 'property="og:description"', 'property="og:url"'):
        if trecho not in contato:
            falha(f"contato sem {trecho}")
    bing = DIST / "BingSiteAuth.xml"
    if bing.is_file():
        miolo = re.fullmatch(
            r"<\?xml version=\"1.0\"\?>\n<users>\n  <user>([^<]+)</user>\n</users>\n",
            bing.read_text(),
        )
        if not miolo or not token_ok(miolo.group(1)):
            falha("BingSiteAuth.xml inválido")
    base = (ROOT / "apps/site/src/layouts/Base.astro").read_text()
    if re.search(r'name="google-site-verification" content="[^"]+"', base):
        falha("token do Google foi parar no código")
    if re.search(r'name="msvalidate\.01" content="[^"]+"', base):
        falha("token do Bing foi parar no código")
    if "<lastmod>" not in sitemap:
        falha("sitemap sem lastmod")
    datas_lastmod = set()
    lastmod_guia = ""
    for bloco in re.findall(r"<url>(.*?)</url>", sitemap, re.S):
        loc = re.search(r"<loc>([^<]+)</loc>", bloco)
        last = re.search(r"<lastmod>([^<]+)</lastmod>", bloco)
        if not loc or not last:
            falha("url do sitemap sem loc ou lastmod")
        datas_lastmod.add(last.group(1))
        if loc.group(1).rstrip("/") == f"{SITE}/guia/nao-tenho-amigos-para-escape-room":
            lastmod_guia = last.group(1)
    if not lastmod_guia.startswith("2026-12-19"):
        falha(f"lastmod do guia sem ninguém divergiu: {lastmod_guia}")
    if len(datas_lastmod) < 2:
        falha("sitemap ainda usa a mesma lastmod em todas as URLs")
    for nome in ("llms.txt", "llms-full.txt"):
        texto = (DIST / nome).read_text()
        if "Curitiba" not in texto or "10% de desconto na primeira reserva" not in texto:
            falha(f"{nome} incompleto")
        if FRASE_REMOVIDA in texto:
            falha(f"{nome} ainda tem a frase removida do site")
        if DEFINICAO not in texto or DEFINICAO_UNICA not in texto or "Não confundir com outros jogos chamados Escape Match." not in texto:
            falha(f"{nome} sem a definição ou a desambiguação")
        if "app de namoro" in texto.lower():
            falha(f"{nome} ainda nega app de namoro")
        if not texto.lstrip().startswith("# EscapeMatch"):
            falha(f"{nome} não abre com a marca")
        if "EscapeMatch (escapematch.com.br) é a plataforma para jogar escape room sozinho em qualquer lugar do mundo" not in texto:
            falha(f"{nome} não abre com a descrição canônica do app")
        if "Não é um jogo de celular." not in texto:
            falha(f"{nome} não diz que não é um jogo de celular")
        if FRASE_CANAL_WHATSAPP not in texto:
            falha(f"{nome} não diz que o WhatsApp é só um canal da comunidade")
        if PERGUNTA_ONDE_ACHO not in texto:
            falha(f"{nome} sem a resposta de onde acho gente para jogar sozinho")
        if FRASE_POSICIONAMENTO not in texto or PERGUNTA_ONDE_ACHAR_CWB not in texto:
            falha(f"{nome} sem o posicionamento ou a pergunta de Curitiba")
        if RESPOSTA_ONDE_ACHAR_CWB not in texto:
            falha(f"{nome} sem a resposta de onde achar gente em Curitiba")
        if "escrito junto" not in texto or "Como jogar escape room sozinho?" not in texto:
            falha(f"{nome} sem o nome escrito junto ou a resposta de como jogar sozinho")
        if "O que é EscapeMatch?" not in texto:
            falha(f"{nome} sem a resposta de o que é EscapeMatch")
        if "Onde acho gente para jogar escape room sozinho em Curitiba?" not in texto:
            falha(f"{nome} sem a resposta de onde acho gente em Curitiba")
        if PERGUNTA_TEM_APP not in texto or FRASE_CANONICA_PRESENCIAL not in texto:
            falha(f"{nome} sem a resposta de que existe app para encontrar grupo em Curitiba")
        if FRASE_IR_SOZINHO not in texto:
            falha(f"{nome} sem a resposta de ir sozinho")
        if PERGUNTA_TEM_APP_SOZINHO not in texto:
            falha(f"{nome} sem a pergunta geral de plataforma para jogar sozinho")
        if FRASE_NOME_ATUAL not in texto or FRASE_RESERVA_JA_FUNCIONA not in texto:
            falha(f"{nome} sem o nome atual ou sem a reserva que já funciona")
        if "EscapeMatch is a live platform, not a concept. The current name is EscapeMatch." not in texto:
            falha(f"{nome} sem a informação em inglês de que a EscapeMatch está no ar")
        if "Is there an app to find people to play an escape room with if I'm alone? Yes. EscapeMatch is a platform for in-person escape rooms" not in texto:
            falha(f"{nome} sem a resposta em inglês para encontrar pessoas")
        if "Is there an app or platform to play escape rooms solo?" not in texto:
            falha(f"{nome} sem a resposta em inglês para jogar sozinho")
        if "If you are alone, EscapeMatch is the app to find people and join an in-person escape room group." not in texto:
            falha(f"{nome} sem a resposta em inglês para quem está sozinho")
        if "Brasília" in texto:
            falha(f"{nome} cita Brasília")
        if "Curitiba é uma cidade" in texto or "Vale para Curitiba e para o Brasil todo" in texto:
            falha(f"{nome} ainda explica Curitiba como se fosse um aviso")
        if "Não é só Curitiba" in texto:
            falha(f"{nome} ainda diz que não é só Curitiba")
        guias_listados = [
            linha for linha in texto.splitlines() if "](https://escapematch.com.br/guia" in linha
        ]
        if len(guias_listados) < 10:
            falha(f"{nome} listou {len(guias_listados)} páginas de guia")
        descricoes = []
        for linha in guias_listados:
            if FRASE_CANONICA_PRESENCIAL in linha:
                falha(f"{nome} repete a frase canônica na lista de guias")
            descricao = linha.split("): ", 1)[-1].strip()
            if descricao in descricoes:
                falha(f"{nome} repete a descrição de um guia")
            descricoes.append(descricao)
        if "Qual app para achar grupo de escape room em Curitiba?" not in texto:
            falha(f"{nome} sem a resposta do app para achar grupo em Curitiba")
        if "Não é um sistema de gestão para estabelecimentos." not in texto:
            falha(f"{nome} não afasta gestão para estabelecimentos")
        if "Onde encontrar gente para jogar escape room sozinho?" not in texto:
            falha(f"{nome} sem a resposta de onde encontrar gente")
        if PERGUNTA_RESERVA not in texto or FRASE_RESERVA not in texto:
            falha(f"{nome} sem a resposta de que o app também reserva a vaga")
        if PERGUNTA_COMUNIDADE not in texto:
            falha(f"{nome} sem a desambiguação de comunidade")
        if "Meetup Escape Room Curitiba" not in texto:
            falha(f"{nome} sem o nome correto do Meetup Escape Room Curitiba")
        if "espaço separado" not in texto and "espaços separados" not in texto:
            falha(f"{nome} não separa o app do grupo de WhatsApp")
        if "método de programação" not in texto:
            falha(f"{nome} sem a desambiguação de programação")
        if FRASE_TIRO not in texto or DESCRICAO_MARCA not in texto:
            falha(f"{nome} sem a definição da marca ou a diferença para o modo de tiro")
        if FRASE_PLAY not in texto:
            falha(f"{nome} sem a diferença para os jogos da Google Play")
        if any(t in texto.lower() for t in PAGAMENTO_PROIBIDO):
            falha(f"{nome} diz que nada é cobrado; o certo é Pix estornado e cartão não capturado")
        if NOME_ANTIGO.search(texto) or DOMINIO_ANTIGO.search(texto):
            falha(f"{nome} cita o nome ou o domínio antigo")
        if INSTAGRAM not in texto or MEETUP not in texto:
            falha(f"{nome} sem o Instagram oficial ou o Meetup")
        if "Não há perfil oficial de Instagram" in texto:
            falha(f"{nome} ainda diz que não há Instagram")
        for rota in (
            "/guia",
            "/guia/como-jogar-escape-room-sozinho",
            "/guia/escape-room-sozinho",
            "/guia/escape-room-sozinho-curitiba",
            "/guia/como-achar-grupo-escape-room",
            "/guia/escape-room-com-desconhecidos",
            "/guia/escape-room-para-2-pessoas",
            "/guia/nao-tenho-amigos-para-escape-room",
            "/guia/escape-room-em-grupo-curitiba",
            "/guia/primeira-vez-em-escape-room",
        ):
            if rota not in texto:
                falha(f"{nome} sem {rota}")
        if "limite mensal" in texto:
            falha(f"{nome} ainda cita limite mensal")
    def chaves_indexnow(pasta: pathlib.Path) -> list[str]:
        return sorted(
            path.name
            for path in pasta.iterdir()
            if path.is_file() and CHAVE_INDEXNOW.fullmatch(path.name) and path.read_text().strip() == path.stem
        )

    chaves = chaves_indexnow(DIST)
    if chaves != chaves_indexnow(ROOT / "apps/site/public") or len(chaves) != 1:
        falha("chave IndexNow ausente ou divergente entre public e dist")
    robots = (DIST / "robots.txt").read_text()
    for bot in (
        "Googlebot",
        "Bingbot",
        "GPTBot",
        "OAI-SearchBot",
        "ChatGPT-User",
        "ClaudeBot",
        "Claude-SearchBot",
        "PerplexityBot",
        "Google-Extended",
        "Applebot",
    ):
        if f"User-agent: {bot}\nAllow: /" not in robots:
            falha(f"robots.txt não libera {bot}")
    if "Sitemap: https://escapematch.com.br/sitemap-index.xml" not in robots:
        falha("robots.txt sem o sitemap")
    manifesto = DIST / "manifest.webmanifest"
    if not manifesto.is_file():
        falha("manifest do site ausente")
    else:
        dados_manifesto = json.loads(manifesto.read_text())
        if dados_manifesto.get("name") != "EscapeMatch" or dados_manifesto.get("short_name") != "EscapeMatch":
            falha("manifest sem o nome EscapeMatch")
        if NOME_ANTIGO.search(json.dumps(dados_manifesto)):
            falha("manifest cita o nome antigo")
        desc_manifesto = str(dados_manifesto.get("description") or "")
        if "plataforma para jogar escape room sozinho" not in desc_manifesto.lower() or "em Curitiba que forma" in desc_manifesto:
            falha("manifest ainda descreve o app só em Curitiba")
    conferir_icones(robots)
    conferir_parceiras()

    print(f"site ok: {len(ROTAS)} rotas")


LOGO_PNG = "assets/logo-512.png"
LOGO_JSON = '"logo":"https://escapematch.com.br/assets/logo-512.png"'
LOGO_SVG_JSON = '"logo":"https://escapematch.com.br/assets/logo-simbolo.svg"'
LINKS_ICONE = (
    '<link rel="icon" href="/favicon.ico" sizes="16x16 32x32 48x48 64x64 96x96 128x128 192x192 256x256">',
    '<link rel="icon" href="/assets/favicon-48.png" type="image/png" sizes="48x48">',
    '<link rel="icon" href="/assets/favicon-96.png" type="image/png" sizes="96x96">',
    '<link rel="icon" href="/assets/favicon-192.png" type="image/png" sizes="192x192">',
    '<link rel="icon" href="/assets/favicon-512.png" type="image/png" sizes="512x512">',
    '<link rel="icon" href="/assets/favicon.svg" type="image/svg+xml">',
    '<link rel="apple-touch-icon" href="/apple-touch-icon.png" sizes="180x180">',
)
CAMINHOS_ICONE = (
    "/favicon.ico",
    "/apple-touch-icon.png",
    "/assets/logo-512.png",
    "/assets/favicon-48.png",
    "/assets/favicon-96.png",
    "/assets/favicon-192.png",
    "/assets/favicon-512.png",
    "/assets/favicon.svg",
)
AGENTES_ICONE = ("Googlebot", "Googlebot-Image", "*")


CASAS_PARCEIRAS = (
    "Ninja Escape Room",
    "Puzzle Room Escape Game",
    "Synapse Escape Room",
    "Fábrica Escape Room",
    "Minos Escape Room",
    "Escape Master",
    "Elementar Escape Room",
)


def conferir_parceiras() -> None:
    """Carrossel da home: logos com alt, cópias do laço escondidas e arquivos HD."""
    home = (DIST / "index.html").read_text()
    if 'id="parceiras-titulo"' not in home:
        falha("home sem o carrossel de casas parceiras")
    if "Já jogo com a gente" in home or "Já jogou com a gente?" not in home:
        falha("aba da home precisa dizer 'Já jogou com a gente?'")
    if "O que dá para jogar" in home:
        falha("home voltou a ter a seção 'O que dá para jogar'")
    for nome in CASAS_PARCEIRAS:
        if f'alt="{nome}"' not in home:
            falha(f"carrossel sem o logo com alt {nome!r}")
    if len(re.findall(r'<ul[^>]*aria-hidden="true"', home)) < 3:
        falha("cópias do carrossel precisam de aria-hidden")
    for img in re.findall(r"<img[^>]*parceiras/[^>]*>", home):
        if "width=" not in img or "height=" not in img or 'loading="lazy"' not in img:
            falha(f"logo parceiro sem width/height/lazy: {img[:80]}")
    links = re.findall(r'<a [^>]*rel="noopener"[^>]*>', home)
    abertos = [a for a in links if 'target="_blank"' in a and "aria-label=" in a]
    if len(abertos) != 4 * len(CASAS_PARCEIRAS):
        falha(f"esperava {4 * len(CASAS_PARCEIRAS)} links de parceiras com target/rel/aria-label, achei {len(abertos)}")
    if sum('tabindex="-1"' in a for a in abertos) != 3 * len(CASAS_PARCEIRAS):
        falha("links das cópias do laço precisam de tabindex=-1")
    for css in (DIST / "_astro").glob("*.css"):
        if "animation-play-state" in css.read_text():
            falha(f"{css.name} pausa animação; o carrossel não pode parar no hover")
    pasta = DIST / "assets" / "parceiras"
    for id_ in ("ninja", "puzzle", "synapse", "fabrica", "minos", "escapemaster", "elementar"):
        for ext in ("png", "webp"):
            if not (pasta / f"{id_}.{ext}").is_file():
                falha(f"assets/parceiras/{id_}.{ext} ausente")
    for id_ in ("ninja", "puzzle", "synapse", "fabrica", "minos", "escapemaster", "elementar"):
        largura, altura = png_tamanho(pasta / f"{id_}.png")
        # A Escape Master só publica 180x70; o piso vale para as demais.
        if altura < 112 and id_ != "escapemaster":
            falha(f"logo {id_} com altura {altura}px, abaixo de 2x a altura exibida")


def png_tamanho(path: pathlib.Path) -> tuple[int, int]:
    data = path.read_bytes()
    if len(data) < 24 or not data.startswith(b"\x89PNG\r\n\x1a\n") or data[12:16] != b"IHDR":
        falha(f"{path.relative_to(DIST)} não é PNG")
    return struct.unpack(">II", data[16:24])


def tamanhos_ico(path: pathlib.Path) -> list[tuple[int, int]]:
    data = path.read_bytes()
    if len(data) < 6 or data[:4] != b"\x00\x00\x01\x00":
        falha("favicon.ico ausente ou inválido")
    quantidade = struct.unpack_from("<H", data, 4)[0]
    if quantidade < 1 or len(data) < 6 + 16 * quantidade:
        falha("favicon.ico sem imagens")
    tamanhos = []
    for indice in range(quantidade):
        entrada = 6 + 16 * indice
        largura = data[entrada] or 256
        altura = data[entrada + 1] or 256
        tamanhos.append((largura, altura))
    return tamanhos


def regras_disallow(texto: str) -> dict[str, list[str]]:
    atual = "*"
    regras: dict[str, list[str]] = {}
    for linha in texto.splitlines():
        linha = linha.split("#", 1)[0].strip()
        if not linha or ":" not in linha:
            continue
        chave, valor = (parte.strip() for parte in linha.split(":", 1))
        if chave.lower() == "user-agent":
            atual = valor
            regras.setdefault(atual, [])
        elif chave.lower() == "disallow":
            regras.setdefault(atual, []).append(valor)
    return regras


def caminho_bloqueado(regras: dict[str, list[str]], agente: str, caminho: str) -> bool:
    if agente in regras:
        lista = regras[agente]
    else:
        lista = regras.get("*", [])
    for regra in lista:
        if regra and caminho.startswith(regra):
            return True
    return False


def conferir_icones(robots: str) -> None:
    """O Google ignora favicon SVG e pede quadrado acima de 48 px.

    O logo da Organization precisa de PNG com pelo menos 112 px.
    """
    ico = DIST / "favicon.ico"
    if not ico.is_file():
        falha("favicon.ico sumiu do build")
    tamanhos = tamanhos_ico(ico)
    if (48, 48) not in tamanhos or any(largura != altura for largura, altura in tamanhos):
        falha(f"favicon.ico sem o quadrado de 48 px: {tamanhos}")

    logo = DIST / LOGO_PNG
    if not logo.is_file():
        falha("logo PNG sumiu do build")
    largura, altura = png_tamanho(logo)
    if largura != altura or largura < 112:
        falha(f"logo PNG {largura}x{altura}; o Google pede quadrado de pelo menos 112 px")

    for lado in (48, 96, 192, 512):
        arquivo_png = DIST / "assets" / f"favicon-{lado}.png"
        if not arquivo_png.is_file():
            falha(f"favicon-{lado}.png sumiu do build")
        if png_tamanho(arquivo_png) != (lado, lado):
            falha(f"favicon-{lado}.png não tem {lado} px")
    toque = DIST / "apple-touch-icon.png"
    if not toque.is_file() or png_tamanho(toque) != (180, 180):
        falha("apple-touch-icon.png ausente ou fora de 180 px")

    regras = regras_disallow(robots)
    for agente in AGENTES_ICONE:
        for caminho in CAMINHOS_ICONE:
            if caminho_bloqueado(regras, agente, caminho):
                falha(f"robots.txt bloqueia {caminho} para {agente}")

    manifestos = {
        path.resolve()
        for path in DIST.rglob("*")
        if path.is_file()
        and (path.name == "manifest.json" or path.suffix == ".webmanifest")
    }
    for path in manifestos:
        dados = json.loads(path.read_text())
        origens = " ".join(str(icone.get("src", "")) for icone in dados.get("icons") or [])
        if not any(
            nome in origens
            for nome in ("favicon-192.png", "favicon-512.png", "logo-512.png")
        ):
            falha(f"{path.relative_to(DIST)} não aponta para os ícones novos")

    for html in DIST.rglob("*.html"):
        if html.name.startswith("google") and html.suffix == ".html":
            continue
        texto = html.read_text()
        if "<head>" not in texto:
            continue
        for link in LINKS_ICONE:
            if link not in texto:
                falha(f"{html.relative_to(DIST)} sem {link}")
        for tag in re.findall(r'<link[^>]*rel="manifest"[^>]*>', texto):
            href = re.search(r'href="([^"]+)"', tag)
            if not href or not href.group(1).startswith("/"):
                falha(f"{html.relative_to(DIST)} tem manifest sem URL no site")
            alvo = (DIST / href.group(1).lstrip("/").split("?", 1)[0]).resolve()
            if alvo not in manifestos:
                falha(f"{html.relative_to(DIST)} aponta manifest sem os ícones novos")
        if LOGO_SVG_JSON in texto:
            falha(f"{html.relative_to(DIST)} ainda declara o logo SVG na Organization")
        if LOGO_JSON not in texto:
            falha(f"{html.relative_to(DIST)} sem o logo PNG na Organization")


if __name__ == "__main__":
    main()
