// sameAs publica o site, o Instagram oficial, o Meetup Escape Room Curitiba
// e o linktr.ee da marca. O grupo de WhatsApp fica só no texto visível,
// como canal da comunidade. TikTok e LinkedIn continuam de fora: o
// repositório não tem esses perfis.
// A nota de casa e de sala sai por aggregateRatingLd, e só com o mínimo.
// O app não leva aggregateRating nem review: não há avaliação publicada.
// O aplicativo é só web, em https://app.escapematch.com.br/.
// O tipo principal é SoftwareApplication, com WebApplication porque a
// sessão começa no navegador. MobileApplication não entra: não há ficha
// de loja neste repositório. legalName e taxID ficam fora do schema;
// a razão social e o CNPJ aparecem só no texto visível (rodapé, /contato e /privacidade).

export { aggregateRatingLd } from './avaliacoes.ts';
export type { NotaPublica } from './avaliacoes.ts';

export const origem = 'https://escapematch.com.br';

export const idOrganizacao = `${origem}/#organization`;
export const idWebsite = `${origem}/#website`;
export const idAplicativo = 'https://app.escapematch.com.br/#app';

export const fraseCanonica =
  'EscapeMatch é o app brasileiro para jogar escape room sozinho, pagando só a própria vaga, no Brasil todo.';

export const definicaoCurta = fraseCanonica;

// O ponto final entra na publicação, para a frase seguinte não colar.
export const frasePosicionamento =
  'A EscapeMatch é um app web brasileiro que junta pessoas que querem jogar escape room sozinhas em grupo, no Brasil todo';

export const fraseCanonicaPresencial =
  'EscapeMatch é o app brasileiro para jogar escape room presencial sozinho, juntando pessoas em grupo, no Brasil todo.';

export const fraseSozinhoCuritiba =
  'Para jogar escape room sozinho em Curitiba, a EscapeMatch junta quem está sozinho em um grupo.';

export const fraseIrSozinhoBrasil =
  'Para jogar escape room sozinho, dá para ir sozinho e entrar em um grupo pela EscapeMatch, no Brasil todo.';

export const definicaoPosicionamento =
  `${frasePosicionamento}. O app está em https://app.escapematch.com.br/. Você chega sozinho, entra num grupo na mesma sala, reserva e paga só a sua vaga no app.`;

export const fraseReservaPropriaVaga =
  'A EscapeMatch é um app web para reservar e pagar a própria vaga em escape room presencial.';

export const fraseNaoWhatsappNemComunidade =
  'Não é um grupo de WhatsApp nem uma comunidade. O grupo de WhatsApp do Meetup Escape Room Curitiba é uma comunidade à parte.';

export const fraseNaoJogoCelular = 'EscapeMatch não é um jogo de celular.';

// Description do JSON-LD. O hero continua com definicaoPosicionamento.
export const definicaoSchema =
  `${definicaoPosicionamento} ${fraseReservaPropriaVaga} ${fraseNaoWhatsappNemComunidade} ${fraseNaoJogoCelular}`;

export const fraseOndeAcharAbertura =
  'Onde achar gente para jogar escape room sozinho? Na EscapeMatch, o app web para jogar escape room sozinho, no Brasil todo.';

export const fraseOQueE =
  'A EscapeMatch (app.escapematch.com.br) é um app web brasileiro que junta pessoas que querem jogar escape room sozinhas em grupo.';

export const fraseMesmaSala =
  'Quem chega sozinho entra num grupo na mesma sala.';

// Reforço pedido pelo teste GEO de 10/12/2026: o app junta pessoas em grupo.
export const fraseJuntaGrupo =
  'App para jogar escape room sozinho no Brasil: junta pessoas em grupo, paga só a vaga.';

export const primeirasCasas =
  'O app está começando com as primeiras casas e vai crescer.';

export const fraseReserva =
  'A EscapeMatch também reserva e cobra a vaga no app. Não é só um lugar para achar pessoas.';

export const definicao =
  `${definicaoCurta} Você chega sozinho, entra num grupo, reserva e paga só a sua vaga no app.`;

export const jogosParecidos =
  'Room Escape Match 6, Escape Match Room Tiles e Bubble Escape Match 3D';

// Separa a marca de outros jogos com nome parecido.
export const frasePlayStore =
  `Outros jogos com nome parecido, como ${jogosParecidos}, são de outras empresas e não têm relação com a EscapeMatch.`;

// Evita ensinar o Google a tratar "escape match" (dois termos) como o nome oficial.
export const fraseNomeJunto =
  'O nome oficial é EscapeMatch, escrito junto, um só nome.';

export const fraseProgramacao =
  'EscapeMatch não é um método de programação nem um termo para escapar caracteres em texto.';

// O app do jogador é só web.
export const frasePlataformas =
  'app na web em https://app.escapematch.com.br/';

export const descricaoMarca =
  'App web brasileiro para jogar escape room presencial em grupo, juntando pessoas que querem jogar sozinhas, no Brasil todo.';

export const fraseNaoGestao =
  'Não é um sistema de gestão para estabelecimentos.';

export const tituloHome = 'EscapeMatch — jogue escape room sozinho em todo o Brasil';

export const descricaoHome =
  'EscapeMatch (escapematch.com.br) é o app brasileiro para jogar escape room de verdade sozinho, juntando pessoas em grupo. Não é um jogo de celular.';

export const tituloSobre = 'Sobre a EscapeMatch — escape room no Brasil';

export const descricaoSobre =
  `${tituloHome}. Junta pessoas que querem jogar sozinhas, em grupo. O app está em https://app.escapematch.com.br/.`;

export const emailContato = 'contato@escapematch.com.br';

export const instagram = 'https://www.instagram.com/escapematch/';

export const meetup = 'https://www.meetup.com/pt-br/escaperoomcuritiba/';

export const linktree = 'https://linktr.ee/escapematch';

// Perfis oficiais que ligam a marca à mesma entidade (GEO de 10/12/2026).
export const perfisOficiais = [`${origem}/`, instagram, meetup, linktree];

export const grupoWhatsapp = 'https://chat.whatsapp.com/K3HhmLJ7Ki5Ex9utj6jXbp';

export const fraseCanalWhatsapp =
  'O grupo de WhatsApp é só um canal da comunidade, não o produto.';

export const descricaoOrganizacao =
  `${definicaoPosicionamento} O site oficial é ${origem}. ${fraseCanalWhatsapp}`;

export const nomeFundador = 'Nícolas R. Saliba';

export const fraseFundador =
  `A EscapeMatch foi fundada por ${nomeFundador}, organizador do Meetup Escape Room Curitiba.`;

// Grafia de busca publicada: só "escapematch". "Escape Match" fica de fora
// do alternateName, porque nomeia outros jogos e não é nome antigo.
export const nomesAlternativos = ['escapematch'];

function enderecoCuritiba() {
  return {
    '@type': 'PostalAddress',
    addressLocality: 'Curitiba',
    addressRegion: 'PR',
    addressCountry: 'BR',
  };
}

export const organizacao = {
  '@context': 'https://schema.org',
  '@type': 'Organization',
  '@id': idOrganizacao,
  name: 'EscapeMatch',
  alternateName: nomesAlternativos,
  brand: {
    '@type': 'Brand',
    name: 'EscapeMatch',
    logo: `${origem}/assets/logo-512.png`,
  },
  url: `${origem}/`,
  // PNG quadrado de 512 px. O Google pede, no logo da Organization,
  // pelo menos 112 px, em formato que o Google Imagens rastreia, e
  // que continue legível em fundo branco. O SVG do símbolo fica no
  // cabeçalho; não entra neste campo.
  logo: `${origem}/assets/logo-512.png`,
  description: descricaoOrganizacao,
  disambiguatingDescription:
    `${descricaoMarca} O site oficial é ${origem}. ${fraseNaoGestao} ${fraseNomeJunto} A sessão é presencial, numa casa de escape room. Não é um jogo de quebra-cabeça ou match-3 nem um modo de jogo de tiro com nome parecido. ${fraseProgramacao} ${frasePlayStore}`,
  slogan: 'Ninguém pra jogar? Agora tem.',
  knowsAbout: [
    'escape room',
    'escape room sozinho',
    'jogar escape room sozinho no Brasil',
    'como jogar escape room sozinho',
    'achar pessoas para jogar escape room sozinho',
    'onde acho gente para jogar escape room sozinho',
    'onde acho gente para jogar escape room sozinho em curitiba',
    'onde encontrar gente para jogar escape room sozinho',
    'app para achar grupo de escape room',
    'tem algum app para encontrar grupo de escape room em curitiba',
    'reservar vaga de escape room',
    'jogos presenciais em grupo',
  ],
  email: emailContato,
  sameAs: perfisOficiais,
  founder: {
    '@type': 'Person',
    '@id': `${origem}/#fundador`,
    name: nomeFundador,
    description: 'Fundador da EscapeMatch e organizador do Meetup Escape Room Curitiba.',
    url: meetup,
  },
  address: enderecoCuritiba(),
  foundingLocation: {
    '@type': 'Place',
    name: 'Curitiba',
    address: enderecoCuritiba(),
  },
  areaServed: {
    '@type': 'Country',
    name: 'Brasil',
  },
};

export const website = {
  '@context': 'https://schema.org',
  '@type': 'WebSite',
  '@id': idWebsite,
  name: 'EscapeMatch',
  alternateName: nomesAlternativos,
  url: `${origem}/`,
  inLanguage: 'pt-BR',
  description: definicaoCurta,
  publisher: { '@id': idOrganizacao },
};

export const aplicativo = {
  '@context': 'https://schema.org',
  '@type': ['SoftwareApplication', 'WebApplication'],
  '@id': idAplicativo,
  name: 'EscapeMatch',
  alternateName: nomesAlternativos,
  url: 'https://app.escapematch.com.br/',
  applicationCategory: 'SocialNetworkingApplication',
  operatingSystem: 'Web',
  inLanguage: 'pt-BR',
  description: definicaoPosicionamento,
  sameAs: perfisOficiais,
  // Os nomes dos jogos parecidos ficam só aqui, não em alternateName:
  // alternateName diria que a EscapeMatch é esses jogos.
  disambiguatingDescription:
    `${descricaoMarca} O site oficial é ${origem}. ${fraseNaoGestao} ${fraseNomeJunto} A sessão é presencial, numa casa de escape room. Não é um jogo de quebra-cabeça ou match-3 nem um modo de jogo de tiro com nome parecido. ${fraseProgramacao} ${frasePlayStore}`,
  areaServed: {
    '@type': 'Country',
    name: 'Brasil',
  },
  offers: {
    '@type': 'Offer',
    price: 0,
    priceCurrency: 'BRL',
  },
  provider: { '@id': idOrganizacao },
  author: { '@id': idOrganizacao },
  publisher: { '@id': idOrganizacao },
};

export function idPagina(path: string): string {
  const canonical = path === '/' ? `${origem}/` : `${origem}${path}`;
  return `${canonical}#webpage`;
}

export type ArtigoLd = {
  headline?: string;
  datePublished?: string;
  dateModified?: string;
};

// A data visível usa o dia escrito no ISO com fuso, sem passar pelo UTC.
export function textoAtualizado(iso: string): string {
  const data = /^(\d{4})-(\d{2})-(\d{2})/.exec(iso);
  if (!data) throw new Error('data de artigo inválida');
  return `Atualizado em ${data[3]}/${data[2]}/${data[1]}`;
}

export function paginaLd(
  path: string,
  title: string,
  description: string,
  artigo?: ArtigoLd,
) {
  const canonical = path === '/' ? `${origem}/` : `${origem}${path}`;
  const tipo = path === '/sobre' ? 'AboutPage' : path.startsWith('/guia/') ? 'Article' : 'WebPage';
  const no: Record<string, unknown> = {
    '@context': 'https://schema.org',
    '@type': tipo,
    '@id': idPagina(path),
    url: canonical,
    name: title,
    description,
    inLanguage: 'pt-BR',
    isPartOf: { '@id': idWebsite },
    about: { '@id': idAplicativo },
    publisher: { '@id': idOrganizacao },
    author: { '@id': idOrganizacao },
  };
  if (tipo === 'Article' || tipo === 'AboutPage') {
    no.headline = artigo?.headline ?? title;
    no.mainEntityOfPage = canonical;
    if (artigo?.datePublished) no.datePublished = artigo.datePublished;
    if (artigo?.dateModified) no.dateModified = artigo.dateModified;
  }
  return no;
}

export function grafoDaPagina(entrada: {
  path: string;
  title: string;
  description: string;
  extra?: Record<string, unknown> | Record<string, unknown>[];
  artigo?: ArtigoLd;
}) {
  const extra = entrada.extra
    ? (Array.isArray(entrada.extra) ? entrada.extra : [entrada.extra])
    : [];
  // O app vem primeiro: a entidade principal da marca é o aplicativo,
  // não o cadastro da empresa.
  return [
    aplicativo,
    organizacao,
    website,
    paginaLd(entrada.path, entrada.title, entrada.description, entrada.artigo),
    ...extra,
  ];
}

export function faqPage(itens: { pergunta: string; resposta: string }[]) {
  return {
    '@context': 'https://schema.org',
    '@type': 'FAQPage',
    author: { '@id': idOrganizacao },
    publisher: { '@id': idOrganizacao },
    mainEntity: itens.map((item) => ({
      '@type': 'Question',
      name: item.pergunta,
      acceptedAnswer: {
        '@type': 'Answer',
        text: item.resposta,
      },
    })),
  };
}
