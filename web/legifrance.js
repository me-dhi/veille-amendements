// Légifrance : client de l'API (portail PISTE) et repérage des références dans les amendements.
// L'API accepte les appels directs depuis le navigateur ; les identifiants restent dans ce navigateur.

const BASE = 'https://api.piste.gouv.fr/dila/legifrance/lf-engine-app/';
const URL_JETON = 'https://oauth.piste.gouv.fr/api/oauth/token';

function lireLS(cle, defaut) {
  try { const v = localStorage.getItem('va.' + cle); return v === null ? defaut : JSON.parse(v); } catch { return defaut; }
}

export const Identifiants = {
  get id() { return lireLS('piste.id', ''); },
  get secret() { return lireLS('piste.secret', ''); },
  get configure() { return !!(this.id && this.secret); },
  enregistrer(id, secret) {
    try {
      localStorage.setItem('va.piste.id', JSON.stringify((id || '').trim()));
      localStorage.setItem('va.piste.secret', JSON.stringify((secret || '').trim()));
    } catch { /* stockage indisponible */ }
    jeton = null;
  },
};

let jeton = null;
let expiration = 0;
const idsCodes = new Map();
const tables = new Map();

export class ErreurLF extends Error {}

async function jetonValide() {
  if (jeton && Date.now() < expiration) return jeton;
  if (!Identifiants.configure) throw new ErreurLF('Ajoutez vos identifiants PISTE dans Réglages › Légifrance.');
  const corps = new URLSearchParams({
    grant_type: 'client_credentials', client_id: Identifiants.id,
    client_secret: Identifiants.secret, scope: 'openid',
  });
  let rep;
  try {
    rep = await fetch(URL_JETON, { method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body: corps });
  } catch {
    throw new ErreurLF('Impossible de joindre PISTE (connexion internet ?).');
  }
  const obj = await rep.json().catch(() => ({}));
  if (!rep.ok || !obj.access_token) {
    if (rep.status === 400 || rep.status === 401) {
      throw new ErreurLF("PISTE a refusé les identifiants : vérifiez le Client ID, le Client Secret et que l'API Légifrance est cochée pour votre application.");
    }
    throw new ErreurLF(`PISTE a répondu ${rep.status}.`);
  }
  jeton = obj.access_token;
  expiration = Date.now() + Math.max(60, (Number(obj.expires_in) || 3600) - 60) * 1000;
  return jeton;
}

async function appeler(chemin, corps) {
  for (let tentative = 0; tentative < 2; tentative++) {
    const j = await jetonValide();
    let rep;
    try {
      rep = await fetch(BASE + chemin, {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + j, 'Content-Type': 'application/json', Accept: 'application/json' },
        body: JSON.stringify(corps),
      });
    } catch {
      throw new ErreurLF('Impossible de joindre Légifrance (connexion internet ?).');
    }
    if (rep.status === 401 && tentative === 0) { jeton = null; continue; }
    if (!rep.ok) {
      const msg = (await rep.json().catch(() => ({}))).message;
      throw new ErreurLF(`Légifrance a répondu ${rep.status}${msg ? ' : ' + msg : ''}.`);
    }
    return rep.json();
  }
  throw new ErreurLF('Identifiants PISTE refusés.');
}

export async function testerConnexion() { jeton = null; await jetonValide(); }

// ---------------------------------------------------------------- recherche

const maintenant = () => Date.now();
const jour = () => new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Paris' });

function requete(fond, champs, filtres, taille = 25, page = 1) {
  return { fond, recherche: { champs, filtres, pageNumber: page, pageSize: taille, operateur: 'ET', sort: 'PERTINENCE', typePagination: 'DEFAUT' } };
}
const champ = (typeChamp, valeur, typeRecherche) => ({ typeChamp, criteres: [{ typeRecherche, valeur, operateur: 'ET' }], operateur: 'ET' });

export const PORTEES = { codes: ['Codes', 'CODE_DATE'], lois: ['Lois et décrets', 'LODA_DATE'], tout: ['Tout Légifrance', 'ALL'] };

export async function rechercher(texte, portee = 'codes', page = 1) {
  const fond = (PORTEES[portee] || PORTEES.codes)[1];
  const filtres = portee === 'tout' ? [] : [{ facette: 'DATE_VERSION', singleDate: maintenant() }];
  return resultats(await appeler('search', requete(fond, [champ('ALL', texte, 'TOUS_LES_MOTS_DANS_UN_CHAMP')], filtres, 25, page)));
}

export async function trouverArticle(code, numero) {
  const rep = await appeler('search', requete('CODE_DATE', [champ('NUM_ARTICLE', numero, 'EXACTE')],
    [{ facette: 'NOM_CODE', valeurs: [code] }, { facette: 'DATE_VERSION', singleDate: maintenant() }], 10));
  const res = resultats(rep).filter((r) => r.estArticle);
  const cle = cleNumero(numero);
  const r = res.find((x) => cleNumero(x.num) === cle) || res[0];
  if (!r) throw new ErreurLF(`Article ${numero} du ${code.toLowerCase()} introuvable sur Légifrance.`);
  return article(r.id);
}

export async function trouverLoi(numero) {
  const res = resultats(await appeler('search', requete('LODA_DATE', [champ('NUM', numero, 'EXACTE')],
    [{ facette: 'DATE_VERSION', singleDate: maintenant() }], 5)));
  const t = res.find((r) => !r.estArticle) || res[0];
  if (!t) throw new ErreurLF(`Loi n° ${numero} introuvable sur Légifrance.`);
  return t.estArticle && t.texteID ? { ...t, id: t.texteID, num: '', estArticle: false } : t;
}

export async function article(id) {
  const rep = await appeler('consult/getArticle', { id });
  if (!rep.article) throw new ErreurLF('Article introuvable.');
  return analyserArticle(rep.article);
}

export async function identifiantCode(nom) {
  if (idsCodes.has(nom)) return idsCodes.get(nom);
  const res = resultats(await appeler('search', requete('CODE_DATE', [],
    [{ facette: 'NOM_CODE', valeurs: [nom] }, { facette: 'DATE_VERSION', singleDate: maintenant() }], 1)));
  const id = res.map((r) => r.texteID).find((x) => x && x.startsWith('LEGITEXT')) || (res[0] && res[0].texteID);
  if (!id) throw new ErreurLF(`${nom} introuvable sur Légifrance.`);
  idsCodes.set(nom, id);
  return id;
}

export async function tableDesMatieres(nom) {
  if (tables.has(nom)) return tables.get(nom);
  const id = await identifiantCode(nom);
  const rep = await appeler('consult/legi/tableMatieres', { textId: id, date: jour(), nature: 'CODE' });
  const racine = [...noeuds(rep.sections || []), ...articlesTDM(rep.articles || [])];
  if (!racine.length) throw new ErreurLF('Plan du code indisponible.');
  tables.set(nom, racine);
  return racine;
}

// ---------------------------------------------------------------- analyse des réponses

export function nettoyer(s) {
  return String(s || '').replace(/<[^>]+>/g, '').replace(/&nbsp;|&#160;/g, ' ').replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;|&apos;/g, "'")
    .replace(/\s+/g, ' ').trim();
}

export function texteLisible(html) {
  const t = String(html || '').replace(/<br\s*\/?>/gi, '\n').replace(/<\/(p|li|div|h[1-6]|tr)>/gi, '\n')
    .replace(/<[^>]+>/g, '').replace(/&nbsp;|&#160;/g, ' ').replace(/&amp;/g, '&').replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;|&apos;/g, "'");
  return t.split('\n').map((l) => l.replace(/[ \t]+/g, ' ').trim()).filter(Boolean).join('\n\n');
}

function date(v) {
  const ms = typeof v === 'number' ? v : Number(v);
  if (!ms || ms <= 0 || ms > 32e12) return null;
  return new Date(ms);
}

export function cleNumero(s) { return String(s || '').toLowerCase().replace(/[\s.]/g, ''); }

function resultats(rep) {
  const out = [];
  const vus = new Set();
  for (const item of rep.results || []) {
    const titres = item.titles || [];
    const titre = nettoyer((titres[0] && titres[0].title) || item.title || '');
    const texteID = (titres[0] && (titres[0].cid || titres[0].id)) || item.id || null;
    let nb = 0;
    for (const section of item.sections || []) {
      const titreSection = nettoyer(section.title || '');
      for (const ex of section.extracts || []) {
        if ((ex.type || 'articles') !== 'articles' || !ex.id || vus.has(ex.id)) continue;
        vus.add(ex.id);
        out.push({ id: ex.id, titre, num: ex.num || '', extrait: nettoyer((ex.values || []).join(' … ')), section: titreSection, estArticle: true, texteID });
        nb++;
      }
    }
    if (!nb && texteID && !vus.has(texteID)) {
      vus.add(texteID);
      out.push({ id: texteID, titre, num: '', extrait: '', section: '', estArticle: false, texteID });
    }
  }
  return out;
}

function analyserArticle(a) {
  const titres = a.textTitles || [];
  let titreTexte = (titres[0] && (titres[0].titre || titres[0].titreCourt)) || '';
  const ctx = a.context || {};
  if (!titreTexte && ctx.titreTxt && ctx.titreTxt[0]) titreTexte = ctx.titreTxt[0].titre || '';
  const versions = (a.articleVersions || []).filter((v) => v.id).map((v) => ({ id: v.id, etat: v.etat || '', debut: date(v.dateDebut), fin: date(v.dateFin) }))
    .sort((x, y) => (y.debut || 0) - (x.debut || 0));
  return {
    id: a.id || '', num: a.num || '',
    texte: texteLisible(a.texteHtml || a.texte || ''),
    etat: a.etat || a.etatText || '',
    debut: date(a.dateDebut), fin: date(a.dateFin),
    titreTexte: nettoyer(titreTexte),
    chemin: (ctx.titresTM || []).map((t) => nettoyer(t.titre)).filter(Boolean),
    nota: texteLisible(a.notaHtml || a.nota || ''),
    versions,
  };
}

function noeuds(liste) {
  return liste.map((s) => {
    const enfants = [...noeuds(s.sections || []), ...articlesTDM(s.articles || [])];
    return { id: s.id || s.cid || Math.random().toString(36), titre: nettoyer(s.title || s.titre || 'Section'), enfants };
  });
}

function articlesTDM(liste) {
  return liste.filter((a) => a.id).map((a) => {
    const etat = String(a.etat || '').toUpperCase();
    return { id: a.id, titre: 'Article ' + (a.num || ''), articleID: a.id, abroge: !!etat && !etat.startsWith('VIGUEUR'), enfants: [] };
  });
}

export function libelleEtat(etat) {
  const e = String(etat || '').toUpperCase();
  if (e.startsWith('VIGUEUR')) return 'En vigueur';
  return { ABROGE: 'Abrogé', ABROGE_DIFF: 'Abrogé', MODIFIE: 'Version modifiée', MODIFIE_MORT_NE: 'Version modifiée', PERIME: 'Périmé', ANNULE: 'Annulé', TRANSFERE: 'Transféré' }[e] || (e ? e.charAt(0) + e.slice(1).toLowerCase() : '');
}

export function urlArticleSite(id, titreTexte) {
  const code = /^(code|livre)/i.test(titreTexte || '');
  return `https://www.legifrance.gouv.fr/${code ? 'codes' : 'loda'}/article_lc/${id}`;
}

export function urlTexteSite(id) {
  return `https://www.legifrance.gouv.fr/${String(id).startsWith('JORF') ? 'jorf' : 'loda'}/id/${id}`;
}

export function urlRechercheSite(q) {
  const p = new URLSearchParams({ tab_selection: 'all', searchField: 'ALL', query: q || '', page: '1', init: 'true' });
  return 'https://www.legifrance.gouv.fr/search/all?' + p.toString();
}

// ---------------------------------------------------------------- références dans les amendements

export const CODES = [...new Set([
  'Code civil', 'Code de procédure civile', 'Code de commerce', 'Code pénal', 'Code des communes',
  "Code de l'urbanisme", 'Code de justice administrative', "Code de l'action sociale et des familles",
  "Code de l'énergie", "Code de l'entrée et du séjour des étrangers et du droit d'asile",
  "Code de l'expropriation pour cause d'utilité publique", "Code de l'organisation judiciaire",
  'Code de la commande publique', 'Code de la consommation', 'Code de la construction et de l\'habitation',
  'Code de la défense', 'Code de la justice pénale des mineurs', 'Code de la mutualité',
  'Code de la propriété intellectuelle', 'Code de la route', 'Code de la santé publique',
  'Code de la sécurité intérieure', 'Code de la sécurité sociale', 'Code de la voirie routière',
  "Code des procédures civiles d'exécution", 'Code de procédure pénale', 'Code des assurances',
  'Code des douanes', 'Code des impositions sur les biens et services', 'Code des juridictions financières',
  'Code des pensions civiles et militaires de retraite', "Code des pensions militaires d'invalidité et des victimes de guerre",
  'Code des postes et des communications électroniques', "Code des relations entre le public et l'administration",
  'Code du travail', "Code du cinéma et de l'image animée", "Code du domaine de l'Etat",
  'Code du domaine public fluvial et de la navigation intérieure', 'Code du patrimoine', 'Code du service national',
  'Code du sport', 'Code forestier (nouveau)', 'Code général de la fonction publique',
  'Code général de la propriété des personnes publiques', 'Code général des collectivités territoriales',
  'Code général des impôts', 'Code général des impôts, annexe IV', 'Code minier (nouveau)',
  'Code monétaire et financier', 'Code pénitentiaire', 'Code rural et de la pêche maritime', 'Code électoral',
  'Livre des procédures fiscales', "Code de l'environnement", "Code de l'éducation", 'Code de la recherche',
  'Code des transports', 'Code du travail maritime', 'Code des ports maritimes',
])];

const min = (s) => s.toLowerCase().replace(/’/g, "'");
const VARIANTES = new Map();
for (const c of CODES) {
  VARIANTES.set(min(c), c);
  const court = min(c.replace(' (nouveau)', '').replace(', annexe IV', ''));
  if (!VARIANTES.has(court)) VARIANTES.set(court, c);
}
const echapper = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const SUFFIXES = 'bis|ter|quater|quinquies|sexies|septies|octies|nonies|decies|undecies|duodecies|terdecies|quaterdecies|quindecies|sexdecies|septdecies|octodecies|novodecies|vicies|unvicies|duovicies|tervicies';
const NUM = `(?:L\\.?\\s?O\\.?|LO|L|R|D|A)?\\.?\\s?\\d+(?:\\s?[-–‑‐]\\s?\\d+)*(?:\\s(?:${SUFFIXES})\\b)?(?:\\s(?:0\\s)?[A-Z]{1,2}\\b)?`;
const NOMS = [...VARIANTES.keys()].sort((a, b) => b.length - a.length).map(echapper).join('|');
const RX_ARTICLES = new RegExp(`\\barticles?\\s+(${NUM}(?:\\s*(?:,|et|à)\\s*${NUM})*)\\s+(du\\s+même\\s+code|du\\s+présent\\s+code|dudit\\s+code|du\\s+(?:${NOMS}))`, 'gi');
const RX_NUM = new RegExp(NUM, 'g');
const RX_LOIS = /\bloi\s+(?:organique\s+)?n°\s?(\d{2,4}-\d+)(?:\s+du\s+\d{1,2}(?:er)?\s+[\p{L}]+\s+\d{4})?/giu;

export function normaliser(n) {
  return n.replace(/[–‑‐]/g, '-').replace(/ /g, ' ').replace(/\s*-\s*/g, '-')
    .replace(/^([A-Z]+)\.?\s?(?:([A-Z])\.?\s?)?(?=\d)/, (m, a, b) => a + (b || '')).trim();
}

/** Références au droit en vigueur, avec leur position dans le texte. */
export function extraire(texte) {
  const source = String(texte || '').replace(/’/g, "'");
  const out = [];
  let dernier = null;
  RX_ARTICLES.lastIndex = 0;
  let m;
  while ((m = RX_ARTICLES.exec(source))) {
    const brut = min(m[2]).replace(/\s+/g, ' ');
    const code = /même|présent|^dudit/.test(brut) ? dernier : VARIANTES.get(brut.slice(3));
    if (!code) continue;
    dernier = code;
    const debutListe = m.index + m[0].indexOf(m[1]);
    RX_NUM.lastIndex = 0;
    let n;
    while ((n = RX_NUM.exec(m[1]))) {
      const numero = normaliser(n[0]);
      if (!/\d/.test(numero)) continue;
      out.push({ type: 'article', code, numero, libelle: `Art. ${numero} · ${code}`, debut: debutListe + n.index, fin: debutListe + n.index + n[0].length });
    }
  }
  RX_LOIS.lastIndex = 0;
  while ((m = RX_LOIS.exec(source))) {
    const lib = m[0].replace(/\s+/g, ' ');
    out.push({ type: 'loi', numero: m[1], libelle: lib.charAt(0).toUpperCase() + lib.slice(1), debut: m.index, fin: m.index + m[0].length });
  }
  return out.sort((a, b) => a.debut - b.debut);
}

export function cleReference(r) { return r.type === 'article' ? `art|${r.code}|${r.numero}` : `loi|${r.numero}`; }

export function distinctes(textes) {
  const vues = new Set();
  const out = [];
  for (const t of textes) for (const r of extraire(t)) {
    const k = cleReference(r);
    if (!vues.has(k)) { vues.add(k); out.push(r); }
  }
  return out;
}

export function urlRechercheReference(r) {
  return urlRechercheSite(r.type === 'article' ? `article ${r.numero} ${r.code}` : `loi n° ${r.numero}`);
}
