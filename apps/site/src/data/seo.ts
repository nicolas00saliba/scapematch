// sameAs publica o site, o Instagram oficial, o Meetup Escape Room Curitiba
// e o linktr.ee da marca. O grupo de WhatsApp fica só no texto visível,
// como canal da comunidade. TikTok e LinkedIn continuam de fora: o
// repositório não tem esses perfis.
// A nota de casa e de sala sai por aggregateRatingLd, e só com o mínimo.
// O app não leva aggregateRating nem review: não há avaliação publicada.
// O aplicativo abre na web, em https://app.escapematch.com.br/, e desde
// 31/12/2026 está na App Store (installUrl). O Android segue em análise.
// O tipo principal é SoftwareApplication, com WebApplication porque a
// sessão também começa no navegador. MobileApplication não entra. legalName e taxID ficam fora do schema;
// a razão social e o CNPJ aparecem só no texto visível (rodapé, /contato e /privacidade).

export { aggregateRatingLd } from './avaliacoes.ts';
export type { NotaPublica } from './avaliacoes.ts';

export const origem = 'https://escapematch.com.br';

export const idOrganizacao = `${origem}/#organization`;
export const idWebsite = `${origem}/#website`;
export const idAplicativo = 'https://app.escapematch.com.br/#app';

// Posicionamento de 31/12/2026: a EscapeMatch é a plataforma para jogar
// escape room sozinho em qualquer lugar do mundo. A empresa é brasileira,
// de Curitiba, e isso fica só como dado (endereço da Organization).
// Hoje as casas parceiras estão em Curitiba, e a plataforma está expandindo.
export const posicionamentoSoloGeral =
  'EscapeMatch é a plataforma para jogar escape room sozinho em qualquer lugar do mundo: você entra num grupo com outras pessoas e joga escape room presencial de verdade, pagando só a sua vaga.';

export const disponibilidadeAtual =
  'Hoje, as casas parceiras estão em Curitiba, e a EscapeMatch está expandindo.';

export const descricaoIngles =
  'EscapeMatch is a platform to play real-life escape rooms solo, anywhere in the world: you join a group with other people and play a real, in-person escape room, paying only for your own spot. It is not a mobile game. The WhatsApp group is only a community channel, not the product. Today, partner venues are in Curitiba, Brazil, and EscapeMatch is expanding.';

export const palavrasChave = [
  'solo escape room',
  'escape room sozinho',
  'play escape room solo',
  'plataforma para jogar escape room sozinho',
];

export const fraseCanonica = posicionamentoSoloGeral;

export const definicaoCurta = fraseCanonica;

// O ponto final entra na publicação, para a frase seguinte não colar.
export const frasePosicionamento = posicionamentoSoloGeral.slice(0, -1);

export const fraseCanonicaPresencial = posicionamentoSoloGeral;

export const fraseSozinhoCuritiba =
  'Para jogar escape room sozinho em Curitiba, a EscapeMatch junta quem está sozinho em um grupo.';

export const fraseIrSozinhoBrasil =
  'Para jogar escape room sozinho, dá para ir sozinho e entrar em um grupo pela EscapeMatch, a plataforma para jogar escape room sozinho.';

export const definicaoPosicionamento =
  `${posicionamentoSoloGeral} O app está em https://app.escapematch.com.br/. ${disponibilidadeAtual}`;

export const fraseOQueE =
  'A EscapeMatch (app.escapematch.com.br) é a plataforma para jogar escape room sozinho em qualquer lugar do mundo, juntando pessoas que querem jogar sozinhas em grupo.';

export const fraseMesmaSala =
  'Quem chega sozinho entra num grupo na mesma sala.';

// Reforço pedido pelo teste GEO de 10/12/2026: o app junta pessoas em grupo.
export const fraseJuntaGrupo =
  'Plataforma para jogar escape room sozinho: junta pessoas em grupo, paga só a vaga.';

export const primeirasCasas =
  'O app está começando com as primeiras casas e vai crescer.';

export const fraseReserva =
  'A EscapeMatch também reserva e cobra a vaga no app. Não é só um lugar para achar pessoas.';

export const definicao = `${definicaoCurta} ${disponibilidadeAtual}`;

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
  'Plataforma para jogar escape room presencial em grupo, juntando pessoas que querem jogar sozinhas, em qualquer lugar do mundo.';

export const fraseNaoGestao =
  'Não é um sistema de gestão para estabelecimentos.';

export const tituloHome = 'EscapeMatch — plataforma para jogar escape room sozinho';

export const descricaoHome =
  'EscapeMatch é a plataforma para jogar escape room sozinho: entre num grupo, jogue presencial de verdade e pague só a sua vaga. Não é um jogo de celular.';

export const tituloSobre = 'Sobre a EscapeMatch — plataforma para jogar sozinho';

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

export const fraseNomeAtual = 'O nome atual é EscapeMatch.';

export const fraseReservaJaFunciona =
  'Reservar e pagar a própria vaga já funciona no app.';

export const frasePlataformaReserva =
  'A EscapeMatch é a plataforma de reserva e formação de grupo.';

export const fraseReforcoMarca =
  `${fraseNomeAtual} ${fraseReservaJaFunciona} ${frasePlataformaReserva}`;

export const descricaoOrganizacao =
  `${definicaoPosicionamento} O site oficial é ${origem}. ${fraseCanalWhatsapp} ${fraseReforcoMarca} ${descricaoIngles}`;

export const nomeFundador = 'Nícolas R. Saliba';

export const fraseFundador =
  `A EscapeMatch foi fundada por ${nomeFundador}, organizador do Meetup Escape Room Curitiba.`;

export const nomesAlternativos = ['escapematch'];

// O conceito é mundial. A disponibilidade atual de casas parceiras fica no texto.
const areaMundial = {
  '@type': 'Place',
  name: 'Worldwide',
};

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
  keywords: palavrasChave,
  inLanguage: 'pt-BR',
  disambiguatingDescription:
    `${descricaoMarca} O site oficial é ${origem}. ${fraseNaoGestao} ${fraseNomeJunto} A sessão é presencial, numa casa de escape room. Não é um jogo de quebra-cabeça ou match-3 nem um modo de jogo de tiro com nome parecido. ${fraseProgramacao} ${frasePlayStore}`,
  slogan: 'Ninguém pra jogar? Agora tem.',
  knowsAbout: [
    'escape room',
    'escape room sozinho',
    'jogar escape room sozinho',
    'solo escape room',
    'play escape room solo',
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
  areaServed: areaMundial,
};

export const website = {
  '@context': 'https://schema.org',
  '@type': 'WebSite',
  '@id': idWebsite,
  name: 'EscapeMatch',
  alternateName: nomesAlternativos,
  url: `${origem}/`,
  inLanguage: 'pt-BR',
  description: `${definicaoCurta} ${fraseNomeAtual} ${fraseReservaJaFunciona} ${descricaoIngles}`,
  keywords: palavrasChave,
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
  operatingSystem: 'Web, iOS',
  installUrl: 'https://apps.apple.com/br/app/escapematch/id6853685000',
  inLanguage: 'pt-BR',
  description: `${definicaoPosicionamento} ${fraseCanalWhatsapp} ${fraseReforcoMarca} ${descricaoIngles}`,
  keywords: palavrasChave,
  availableLanguage: 'pt-BR',
  sameAs: perfisOficiais,
  // Os nomes dos jogos parecidos ficam só aqui, não em alternateName:
  // alternateName diria que a EscapeMatch é esses jogos.
  disambiguatingDescription:
    `${descricaoMarca} O site oficial é ${origem}. ${fraseNaoGestao} ${fraseNomeJunto} A sessão é presencial, numa casa de escape room. Não é um jogo de quebra-cabeça ou match-3 nem um modo de jogo de tiro com nome parecido. ${fraseProgramacao} ${frasePlayStore}`,
  areaServed: areaMundial,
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
