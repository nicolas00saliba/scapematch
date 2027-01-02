import assert from 'node:assert/strict';
import test from 'node:test';
import {
  aplicativo,
  definicao,
  definicaoCurta,
  descricaoHome,
  descricaoIngles,
  disponibilidadeAtual,
  posicionamentoSoloGeral,
  descricaoMarca,
  descricaoOrganizacao,
  descricaoSobre,
  fraseCanalWhatsapp,
  fraseMesmaSala,
  fraseNaoGestao,
  fraseNomeJunto,
  fraseOQueE,
  frasePlayStore,
  definicaoPosicionamento,
  fraseCanonicaPresencial,
  frasePosicionamento,
  fraseProgramacao,
  origem,
  faqPage,
  grafoDaPagina,
  idAplicativo,
  idOrganizacao,
  idWebsite,
  meetup,
  nomesAlternativos,
  organizacao,
  paginaLd,
  textoAtualizado,
  tituloHome,
  tituloSobre,
  website,
} from './seo.ts';

const prefixo = 'EscapeMatch — plataforma para jogar escape room sozinho';

function chaves(valor: unknown, acc = new Set<string>()): Set<string> {
  if (Array.isArray(valor)) {
    for (const item of valor) chaves(item, acc);
    return acc;
  }
  if (valor && typeof valor === 'object') {
    for (const [chave, item] of Object.entries(valor)) {
      acc.add(chave);
      chaves(item, acc);
    }
  }
  return acc;
}

function idsReferenciados(valor: unknown, acc = new Set<string>()): Set<string> {
  if (Array.isArray(valor)) {
    for (const item of valor) idsReferenciados(item, acc);
    return acc;
  }
  if (!valor || typeof valor !== 'object') return acc;
  for (const [chave, item] of Object.entries(valor)) {
    const referencia = (
      chave === 'publisher'
      || chave === 'author'
      || chave === 'provider'
      || chave === 'isPartOf'
      || chave === 'about'
    ) && item && typeof item === 'object' && Object.keys(item).length === 1 && '@id' in item;
    if (referencia) {
      acc.add(String((item as { '@id': string })['@id']));
    } else if (chave !== '@id') {
      idsReferenciados(item, acc);
    }
  }
  return acc;
}

function idsDefinidos(valor: unknown, acc = new Set<string>()): Set<string> {
  if (Array.isArray(valor)) {
    for (const item of valor) idsDefinidos(item, acc);
    return acc;
  }
  if (valor && typeof valor === 'object') {
    const registro = valor as Record<string, unknown>;
    if (typeof registro['@id'] === 'string' && registro['@type'] != null) {
      acc.add(registro['@id']);
    }
    for (const item of Object.values(registro)) idsDefinidos(item, acc);
  }
  return acc;
}

test('a Organization tem um @id estável e os fatos já publicados', () => {
  assert.equal(organizacao['@id'], 'https://escapematch.com.br/#organization');
  assert.equal(organizacao['@id'], idOrganizacao);
  assert.equal(organizacao.name, 'EscapeMatch');
  assert.equal('legalName' in organizacao, false);
  assert.equal('taxID' in organizacao, false);
  assert.equal(organizacao.brand['@type'], 'Brand');
  assert.equal(organizacao.brand.name, 'EscapeMatch');
  assert.deepEqual(organizacao.alternateName, ['escapematch']);
  assert.deepEqual(nomesAlternativos, organizacao.alternateName);
  assert.equal(organizacao.alternateName.includes('Escape Match'), false);
  assert.equal(organizacao.disambiguatingDescription?.includes('escrito junto'), true);
  assert.equal(aplicativo.disambiguatingDescription?.includes('escrito junto'), true);
  assert.equal(organizacao.disambiguatingDescription?.includes('método de programação'), true);

  assert.equal(frasePosicionamento, 'EscapeMatch é a plataforma para jogar escape room sozinho em qualquer lugar do mundo: você entra num grupo com outras pessoas e joga escape room presencial de verdade, pagando só a sua vaga');
  assert.equal(definicaoPosicionamento, `${posicionamentoSoloGeral} O app está em https://app.escapematch.com.br/. ${disponibilidadeAtual}`);
  assert.equal(fraseOQueE, 'A EscapeMatch (app.escapematch.com.br) é a plataforma para jogar escape room sozinho em qualquer lugar do mundo, juntando pessoas que querem jogar sozinhas em grupo.');
  assert.equal(fraseMesmaSala, 'Quem chega sozinho entra num grupo na mesma sala.');
  assert.equal(organizacao.description, descricaoOrganizacao);
  assert.equal(aplicativo.description, `${definicaoPosicionamento} ${fraseCanalWhatsapp} O nome atual é EscapeMatch. Reservar e pagar a própria vaga já funciona no app. A EscapeMatch é a plataforma de reserva e formação de grupo. ${descricaoIngles}`);
  assert.equal(website.description, `${definicaoCurta} O nome atual é EscapeMatch. Reservar e pagar a própria vaga já funciona no app. ${descricaoIngles}`);
  assert.equal(descricaoOrganizacao.includes(fraseCanalWhatsapp), true);
  assert.equal(website.description.startsWith(definicaoCurta), true);
  assert.equal(organizacao.disambiguatingDescription?.startsWith(descricaoMarca), true);
  assert.equal(organizacao.logo, 'https://escapematch.com.br/assets/logo-512.png');
  assert.deepEqual(organizacao.sameAs, [
    'https://escapematch.com.br/',
    'https://www.instagram.com/escapematch/',
    meetup,
    'https://linktr.ee/escapematch',
  ]);
  assert.deepEqual(aplicativo.sameAs, [
    'https://escapematch.com.br/',
    'https://www.instagram.com/escapematch/',
    meetup,
    'https://linktr.ee/escapematch',
  ]);
  assert.equal(organizacao.founder['@type'], 'Person');
  assert.equal(organizacao.founder.name, 'Nícolas R. Saliba');
  assert.equal(organizacao.founder.url, meetup);
  assert.equal(organizacao.address.addressLocality, 'Curitiba');
  assert.equal(organizacao.address.addressRegion, 'PR');
  assert.equal(organizacao.address.addressCountry, 'BR');
  assert.equal(organizacao.foundingLocation.name, 'Curitiba');
  assert.equal(organizacao.foundingLocation.address.addressRegion, 'PR');
  assert.equal(organizacao.foundingLocation.address.addressCountry, 'BR');
  assert.equal(organizacao.areaServed['@type'], 'Place');
  assert.equal(organizacao.areaServed.name, 'Worldwide');
  assert.equal(organizacao.knowsAbout.includes('reservar vaga de escape room'), true);
  assert.equal('address' in organizacao.areaServed, false);
  assert.equal(aplicativo.areaServed['@type'], 'Place');
  assert.equal(aplicativo.areaServed.name, 'Worldwide');
  const usadas = chaves(organizacao);
  assert.equal(usadas.has('telephone'), false);
  assert.equal(usadas.has('streetAddress'), false);
  assert.equal(usadas.has('award'), false);
});

test('WebSite e WebApplication apontam para a mesma Organization', () => {
  assert.equal(website['@id'], idWebsite);
  assert.equal(website.publisher['@id'], idOrganizacao);
  assert.equal(website.name, 'EscapeMatch');
  assert.deepEqual(aplicativo['@type'], ['SoftwareApplication', 'WebApplication']);
  assert.equal(aplicativo['@id'], idAplicativo);
  assert.equal(aplicativo.name, 'EscapeMatch');
  assert.equal(aplicativo.provider['@id'], idOrganizacao);
  assert.equal(aplicativo.author['@id'], idOrganizacao);
  assert.equal(aplicativo.publisher['@id'], idOrganizacao);
  assert.equal(aplicativo.offers.price, 0);
  assert.equal(aplicativo.offers.priceCurrency, 'BRL');
  assert.equal(aplicativo.operatingSystem, 'Web, iOS');
  assert.equal(aplicativo.installUrl, 'https://apps.apple.com/br/app/escapematch/id6853685000');
  assert.equal('aggregateRating' in aplicativo, false);
});

test('guias e a página sobre publicam author e publisher', () => {
  const guia = paginaLd('/guia/escape-room-sozinho', 'Guia | EscapeMatch', definicaoCurta);
  assert.equal(guia['@type'], 'Article');
  assert.equal(guia.author['@id'], idOrganizacao);
  assert.equal(guia.publisher['@id'], idOrganizacao);
  assert.equal(guia.isPartOf['@id'], idWebsite);
  const sobre = paginaLd('/sobre', tituloSobre, descricaoSobre);
  assert.equal(sobre['@type'], 'AboutPage');
  assert.equal(sobre.headline, tituloSobre);
  assert.equal(sobre.author['@id'], idOrganizacao);
  const home = paginaLd('/', tituloHome, descricaoHome);
  assert.equal(home['@type'], 'WebPage');
  assert.equal(home.about['@id'], idAplicativo);
  const faq = faqPage([{ pergunta: 'O que é a EscapeMatch?', resposta: definicaoCurta }]);
  assert.equal(faq.publisher['@id'], idOrganizacao);
  assert.equal(faq.author['@id'], idOrganizacao);
});

test('o grafo da home fecha as referências e o JSON é válido', () => {
  const blocos = grafoDaPagina({
    path: '/',
    title: tituloHome,
    description: descricaoHome,
    extra: faqPage([{ pergunta: 'O que é a EscapeMatch?', resposta: definicaoCurta }]),
  });
  const texto = JSON.stringify(blocos);
  const lido = JSON.parse(texto) as unknown[];
  assert.equal(Array.isArray(lido), true);
  assert.equal(texto.includes('streetAddress'), false);
  assert.equal(texto.includes('GameApplication'), false);
  assert.equal(texto.includes('MobileApplication'), false);
  assert.equal(texto.includes('ScapeMatch'), false);
  assert.equal(texto.includes('legalName'), false);
  assert.equal(texto.includes('taxID'), false);
  assert.equal(texto.includes('70.100.608'), false);
  assert.equal(texto.includes('ESCAPEMATCH TECNOLOGIA'), false);
  assert.equal(texto.includes('Room Escape Match 6'), true);
  assert.equal(texto.includes('Escape Match Room Tiles'), true);
  assert.deepEqual((lido[0] as { '@type': unknown })['@type'], ['SoftwareApplication', 'WebApplication']);
  assert.equal(texto.includes('"name":"EscapeMatch"'), true);
  const definidos = idsDefinidos(lido);
  for (const id of idsReferenciados(lido)) {
    assert.equal(definidos.has(id), true, id);
  }
  assert.equal(definidos.has(idOrganizacao), true);
});

test('o artigo aceita manchete e datas sem mudar os outros guias', () => {
  const guia = paginaLd('/guia/escape-room-sozinho', 'Guia | EscapeMatch', definicaoCurta);
  assert.equal(guia.headline, 'Guia | EscapeMatch');
  assert.equal('datePublished' in guia, false);
  assert.equal('dateModified' in guia, false);
  const comData = paginaLd(
    '/guia/nao-tenho-amigos-para-escape-room',
    'Não tenho ninguém pra jogar escape room | EscapeMatch',
    definicaoCurta,
    {
      headline: 'Não tenho ninguém pra jogar escape room. O que fazer?',
      datePublished: '2026-11-13T00:00:00-03:00',
      dateModified: '2026-11-15T00:00:00-03:00',
    },
  );
  assert.equal(comData.headline, 'Não tenho ninguém pra jogar escape room. O que fazer?');
  assert.equal(comData.datePublished, '2026-11-13T00:00:00-03:00');
  assert.equal(comData.dateModified, '2026-11-15T00:00:00-03:00');
  assert.equal(textoAtualizado('2026-11-15T00:00:00-03:00'), 'Atualizado em 15/11/2026');
  const home = paginaLd('/', tituloHome, descricaoHome, {
    datePublished: '2026-11-13T00:00:00-03:00',
  });
  assert.equal('datePublished' in home, false);
});

test('título e descrição da home cabem e começam pela marca', () => {
  assert.equal(tituloHome.startsWith(prefixo), true);
  assert.equal(descricaoHome.startsWith('EscapeMatch é a plataforma'), true);
  assert.equal(descricaoSobre.startsWith(prefixo), true);
  assert.equal(tituloHome.length <= 60, true, String(tituloHome.length));
  assert.equal(tituloSobre.length <= 60, true, String(tituloSobre.length));
  assert.equal(descricaoHome.length <= 155, true, String(descricaoHome.length));
  assert.equal(descricaoSobre.length <= 155, true, String(descricaoSobre.length));
  assert.equal(definicao.startsWith(definicaoCurta), true);
  assert.equal(definicaoCurta, 'EscapeMatch é a plataforma para jogar escape room sozinho em qualquer lugar do mundo: você entra num grupo com outras pessoas e joga escape room presencial de verdade, pagando só a sua vaga.');
  assert.equal(definicao.includes(disponibilidadeAtual), true);
  assert.equal(definicaoCurta.includes('plataforma para jogar escape room sozinho'), true);
  assert.equal(definicaoCurta.includes('jogar escape room sozinho'), true);
  assert.equal(definicaoCurta.includes('pagando só a sua vaga'), true);
  assert.equal(definicaoCurta.includes('Não é jogo de celular'), false);
  assert.equal(definicaoCurta.includes('qualquer lugar do mundo'), true);
  assert.equal(definicaoCurta.includes('Brasil'), false);
  assert.equal(definicao.includes('pagando só a sua vaga'), true);
  assert.equal(
    descricaoHome,
    'EscapeMatch é a plataforma para jogar escape room sozinho: entre num grupo, jogue presencial de verdade e pague só a sua vaga. Não é um jogo de celular.',
  );
  assert.equal(
    descricaoSobre,
    `${prefixo}. Junta pessoas que querem jogar sozinhas, em grupo. O app está em https://app.escapematch.com.br/.`,
  );
  const desambiguacaoEsperada =
    `${descricaoMarca} O site oficial é ${origem}. ${fraseNaoGestao} ${fraseNomeJunto} A sessão é presencial, numa casa de escape room. Não é um jogo de quebra-cabeça ou match-3 nem um modo de jogo de tiro com nome parecido. ${fraseProgramacao} ${frasePlayStore}`;
  assert.equal(organizacao.disambiguatingDescription, desambiguacaoEsperada);
  assert.equal(aplicativo.disambiguatingDescription, desambiguacaoEsperada);
  assert.equal(organizacao.knowsAbout.includes('onde acho gente para jogar escape room sozinho'), true);
  assert.equal(descricaoHome.includes('Não é um jogo de celular.'), true);
  assert.equal(descricaoHome.includes('joguinho'), false);
  assert.equal(definicaoPosicionamento.includes('Não é um grupo de WhatsApp'), false);
  assert.equal(fraseCanonicaPresencial, 'EscapeMatch é a plataforma para jogar escape room sozinho em qualquer lugar do mundo: você entra num grupo com outras pessoas e joga escape room presencial de verdade, pagando só a sua vaga.');
  assert.equal(fraseCanonicaPresencial.includes('ScapeMatch'), false);
  assert.equal(fraseCanonicaPresencial.toLowerCase().includes('whatsapp'), false);
  assert.equal(fraseOQueE.includes('ScapeMatch'), false);
  assert.equal(descricaoMarca.includes('Plataforma para jogar'), true);
  assert.equal(descricaoMarca.includes('qualquer lugar do mundo'), true);
  assert.equal(definicao.includes('!'), false);
  assert.equal(descricaoHome.includes('!'), false);
});
