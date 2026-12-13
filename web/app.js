// Veille amendements — app web (GitHub Pages).
// Données : dossier data/ du dépôt, lu sur raw.githubusercontent.com (mis à jour par la collecte).
import * as LF from './legifrance.js';

// ================================================================ outils

const $ = (sel, racine = document) => racine.querySelector(sel);
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const LS = {
  get(k, d) { try { const v = localStorage.getItem('va.' + k); return v === null ? d : JSON.parse(v); } catch { return d; } },
  set(k, v) { try { localStorage.setItem('va.' + k, JSON.stringify(v)); } catch { /* stockage indisponible */ } },
};
const MOIS_COURTS = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
const MOIS = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
function jourDe(iso) { if (!iso) return null; const [a, m, j] = iso.split('-').map(Number); return a ? new Date(a, m - 1, j) : null; }
function memeJour(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate(); }
function jourCourt(iso) {
  const d = jourDe(iso); if (!d) return '';
  const auj = new Date(); const hier = new Date(); hier.setDate(auj.getDate() - 1);
  if (memeJour(d, auj)) return "Aujourd'hui";
  if (memeJour(d, hier)) return 'Hier';
  return `${d.getDate()} ${MOIS_COURTS[d.getMonth()]}`;
}
function jourLong(iso) { const d = jourDe(iso); return d ? `${d.getDate() === 1 ? '1er' : d.getDate()} ${MOIS[d.getMonth()]} ${d.getFullYear()}` : ''; }
function dateLongue(d) { return d ? `${d.getDate() === 1 ? '1er' : d.getDate()} ${MOIS[d.getMonth()]} ${d.getFullYear()}` : ''; }
function heure(d) { return d.toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' }); }
function dateRelative(d) {
  const auj = new Date(); const hier = new Date(); hier.setDate(auj.getDate() - 1);
  if (memeJour(d, auj)) return heure(d);
  if (memeJour(d, hier)) return 'Hier';
  return `${d.getDate()} ${MOIS_COURTS[d.getMonth()]}`;
}
const pluriel = (n, mot) => `${n.toLocaleString('fr-FR')} ${mot}${n > 1 ? 's' : ''}`;
const numTri = (num) => parseInt(String(num).replace(/\D+/g, ''), 10) || 0;
const icone = (d, taille = 16, couleur = 'currentColor', epaisseur = 1.8) =>
  `<svg width="${taille}" height="${taille}" viewBox="0 0 24 24" fill="none" stroke="${couleur}" stroke-width="${epaisseur}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${d}"></path></svg>`;
const I = {
  tray: 'M3 13h5l1 3h6l1-3h5M5 5h14l2 8v6H3v-6z', env: 'M3 6h18v12H3zM3 6l9 7 9-7', envOpen: 'M3 10l9-6 9 6v10H3zM3 10l9 6 9-6',
  flag: 'M5 21V4M5 4h11l-2 4 2 4H5', clock: 'M12 7v5l3 2M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0',
  docs: 'M8 3h8l4 4v12H8zM16 3v4h4M4 7v14h12', hemi: 'M3 21h18M5 21V10M19 21V10M9 21V10M15 21V10M2 10l10-6 10 6z',
  cion: 'M9 11a3 3 0 1 0 0-6 3 3 0 0 0 0 6M3 20c0-3 3-5 6-5s6 2 6 5M17 11a2.5 2.5 0 1 0 0-5M17 14c2.5 0 4 1.7 4 4',
  ok: 'M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0M8 12l3 3 5-6', no: 'M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0M6 6l12 12',
  bulle: 'M4 5h16v11H9l-5 4z', rapp: 'M3 5h18v14H3zM9 11a2 2 0 1 0 0-4 2 2 0 0 0 0 4M6 16c0-2 1.5-3 3-3s3 1 3 3M14 9h4M14 13h4',
  search: 'M11 18a7 7 0 1 1 0-14 7 7 0 0 1 0 14M21 21l-5-5', refresh: 'M20 11a8 8 0 1 0-2.3 5.7M20 4v7h-7',
  pdf: 'M6 2h8l5 5v15H6zM14 2v5h5M12 11v7M9 15l3 3 3-3', livre: 'M4 4h7a3 3 0 0 1 3 3v13a2 2 0 0 0-2-2H4zM20 4h-6M20 4v14h-6',
  boussole: 'M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0M15 9l-2 5-4 1 2-5z', reglages: 'M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z',
  liste: 'M9 6h12M9 12h12M9 18h12M4 6h.01M4 12h.01M4 18h.01', tableau: 'M3 5h18v14H3zM3 10h18M3 15h18M9 5v14',
  etoile: 'M12 3l2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1-4.4-4.3 6.1-.9z', copier: 'M8 8h12v12H8zM4 16V4h12',
  versions: 'M3 12a9 9 0 1 0 3-6.7M3 4v5h5M12 8v4l3 2', fermer: 'M6 6l12 12M18 6L6 18', plus: 'M12 5v14M5 12h14',
  chevron: 'M9 5l7 7-7 7', bas: 'M6 9l6 6 6-6', code: 'M5 4h11a3 3 0 0 1 3 3v13H8a3 3 0 0 1-3-3zM5 17a3 3 0 0 1 3-3h11',
  doc: 'M6 2h8l5 5v15H6zM14 2v5h5M9 13h6M9 17h6', partager: 'M12 3v12M8 7l4-4 4 4M5 12v8h14v-8',
};
const PALETTE = ['#3A7BD5', '#7D5BD6', '#E0457B', '#D9534F', '#E07B1F', '#C9A227', '#3A9E5F', '#1F9E8F', '#5856D6', '#A2845E', '#34A0A4', '#2F80ED'];
function couleurGroupe(cle) {
  let h = 5381; for (const ch of cle) h = ((h * 33) + ch.codePointAt(0)) >>> 0;
  return PALETTE[h % PALETTE.length];
}
function initiales(aut) {
  const mots = String(aut).split(',')[0].split(/\s+/).filter((m) => m && !['M.', 'Mme', 'MM.', 'Mmes'].includes(m));
  return ((mots[0] || '?')[0] + (mots.length > 1 ? mots[mots.length - 1][0] : '')).toUpperCase();
}
function pastille(a, taille = 32) {
  const gouv = /gouvernement/i.test(a.aut);
  const fond = gouv ? '#8E8E93' : couleurGroupe(a.grp || a.aut);
  const contenu = gouv ? icone(I.hemi, Math.round(taille * 0.5), '#fff', 2) : esc(initiales(a.aut));
  return `<span class="pastille" style="width:${taille}px;height:${taille}px;background:${fond};font-size:${Math.round(taille * 0.38)}px">${contenu}</span>`;
}
const STATUTS = {
  'Adopté': 'vert', 'Rejeté': 'gris', 'Retiré': 'orange', 'Tombé': 'orange', 'Non soutenu': 'orange',
  'A discuter': 'bleu', 'En traitement': 'gris', 'Discuté': 'gris',
};
const etiquette = (s) => s ? `<span class="etiquette ${s.startsWith('Irrecevable') ? 'rouge' : (STATUTS[s] || 'gris')}">${esc(s)}</span>` : '';
const statut = (a) => a.sort || a.etat;

// ================================================================ dépôt et données

const params = new URLSearchParams(location.search);
function depotParDefaut() {
  const h = location.hostname;
  if (h.endsWith('.github.io')) return `${h.split('.')[0]}/${location.pathname.split('/').filter(Boolean)[0] || ''}`;
  return '';
}
const R = {
  get depot() { return params.get('depot') || LS.get('depot', '') || depotParDefaut(); },
  get branche() { return LS.get('branche', 'main') || 'main'; },
  base: params.get('donnees'),
  url(chemin) { return this.base ? this.base + chemin : `https://raw.githubusercontent.com/${this.depot}/${this.branche}/${chemin}`; },
};

const D = {
  precedents: new Map(), suites: new Map(),
  index: null, amdts: new Map(), parExamen: new Map(), examens: new Map(), examenMaj: new Map(),
  evts: [], dernier: new Map(), textes: new Map(), encours: null, chargement: false, erreur: null, majLocale: null, version: 0,
};
const etatLocal = {
  lus: LS.get('lus', {}), suivis: new Set(LS.get('suivis', [])),
  premiere: LS.get('premiere', null) || (LS.set('premiere', Date.now()), Date.now()),
};

async function lireJSON(chemin) {
  const rep = await fetch(R.url(chemin), { cache: 'no-cache' });
  if (!rep.ok) throw new Error(rep.status === 404 ? `Fichier introuvable : ${chemin}. La première collecte est-elle terminée ?` : `GitHub a répondu ${rep.status} pour ${chemin}`);
  return rep.json();
}

async function actualiser() {
  if (D.chargement || (!R.depot && !R.base)) { if (!R.depot && !R.base) { D.erreur = 'Indiquez votre dépôt GitHub dans les Réglages.'; rendreTout(); } return; }
  D.chargement = true; rendreBarre();
  try {
    const idx = await lireJSON('data/index.json');
    const actuels = new Set();
    const aCharger = [];
    for (const dos of idx.dossiers) for (const ex of dos.examens) {
      actuels.add(ex.uid);
      D.examens.set(ex.uid, decrireExamen(ex, dos));
      if (D.examenMaj.get(ex.uid) !== (ex.maj || idx.maj)) aCharger.push([dos, ex]);
    }
    for (const ex of [...D.parExamen.keys()]) if (!actuels.has(ex)) {
      for (const u of D.parExamen.get(ex)) D.amdts.delete(u);
      D.parExamen.delete(ex); D.examenMaj.delete(ex); D.examens.delete(ex);
    }
    const fichiers = await Promise.all(aCharger.map(([, ex]) => lireJSON(ex.fichier)));
    aCharger.forEach(([dos, ex], i) => {
      for (const u of D.parExamen.get(ex.uid) || []) D.amdts.delete(u);
      const uids = [];
      for (const a of fichiers[i].amendements) {
        const info = D.examens.get(ex.uid);
        a.dossier = dos.uid; a.dossierNom = dos.nom; a.examen = ex.uid; a.organe = info.organeCourt; a.lecture = ex.lecture;
        a.rang = info.rang; a.partie = info.partie; a.etape = info.libelleEtape; a.lectureCourte = info.lectureCourte;
        a.texteLib = [dos.nom, info.lectureCourte, info.partie ? 'partie ' + info.partie : '', info.libelleEtape].filter(Boolean).join(' · ');
        D.amdts.set(a.uid, a); uids.push(a.uid);
      }
      D.parExamen.set(ex.uid, uids); D.examenMaj.set(ex.uid, ex.maj || idx.maj);
    });
    // rapprochements : amendements déjà déposés à une étape antérieure
    const liens = await Promise.all(idx.dossiers.map((d) => lireJSON(`data/liens/${d.uid}.json`).catch(() => ({ precedents: {} }))));
    D.precedents = new Map(); D.suites = new Map();
    for (const l of liens) for (const [u, lst] of Object.entries(l.precedents || {})) {
      D.precedents.set(u, lst);
      for (const [p, score] of lst) { if (!D.suites.has(p)) D.suites.set(p, []); D.suites.get(p).push([u, score]); }
    }
    D.encours = await lireJSON('data/textes_en_cours.json').catch(() => D.encours);
    const ch = await lireJSON('data/changements.json');
    const anciens = new Set(D.evts.map((e) => e.id));
    D.evts = ch.evenements || [];
    D.dernier = new Map();
    for (const e of D.evts) { const t = Date.parse(e.ts); if (!(D.dernier.get(e.uid) >= t)) D.dernier.set(e.uid, t); }
    D.index = idx;
    D.erreur = idx.statut === 'erreur' ? `Dernière collecte en échec : ${idx.message || ''}` : null;
    D.majLocale = new Date(); D.version++;
    notifier(D.evts, anciens);
  } catch (e) {
    D.erreur = e.message;
  } finally {
    D.chargement = false;
    rendreTout();
  }
}

function estNonLu(uid) {
  const l = etatLocal.lus[uid];
  if (l === 0) return true;
  const t = D.dernier.get(uid);
  return !!t && t > etatLocal.premiere && t > (l || 0);
}
function marquerLu(uids, lu = true) {
  for (const u of [].concat(uids)) etatLocal.lus[u] = lu ? Date.now() : 0;
  LS.set('lus', etatLocal.lus);
}
function basculerSuivi(uids) {
  for (const u of [].concat(uids)) etatLocal.suivis.has(u) ? etatLocal.suivis.delete(u) : etatLocal.suivis.add(u);
  LS.set('suivis', [...etatLocal.suivis]);
}

async function texteDe(a) {
  if (D.textes.has(a.uid)) return D.textes.get(a.uid);
  const p = lireJSON(`data/textes/${a.examen}/${a.uid}.json`).catch(() => ({ absent: true }));
  D.textes.set(a.uid, p);
  const t = await p;
  D.textes.set(a.uid, t);
  return t;
}

// ================================================================ rubriques et listes

// ================================================================ structure des textes : lectures, parties, étapes

const COMMISSIONS = {
  'Finances': 'Commission des finances', 'Affaires sociales': 'Commission des affaires sociales', 'Lois': 'Commission des lois',
  'Défense': 'Commission de la défense', 'Affaires étrangères': 'Commission des affaires étrangères',
  'Affaires économiques': 'Commission des affaires économiques', 'Développement durable': 'Commission du développement durable',
  'Affaires culturelles et éducation': 'Commission des affaires culturelles',
};
function rangLecture(l) {
  const x = String(l || '').toLowerCase();
  if (/1(è|e)re lecture|1re lecture|première lecture/.test(x)) return 1;
  if (/mixte|cmp/.test(x)) return 2;
  if (/nouvelle lecture/.test(x)) return 3;
  if (/lecture définitive/.test(x)) return 4;
  return 9;
}
function lectureCourte(l) {
  return ({ 1: '1re lecture', 2: 'CMP', 3: 'Nouvelle lecture', 4: 'Lecture définitive' })[rangLecture(l)] || String(l || '').replace(/\s*\(.*\)/, '');
}
function decrireExamen(ex, dos) {
  const seance = /séance/i.test(ex.organe);
  const partie = (String(ex.texte || '').match(/Partie\s+([IVX]+)/) || [])[1] || '';
  const seconde = /seconde délibération/i.test(ex.texte || '');
  const rang = rangLecture(ex.lecture);
  // commission au fond : celle qui a reçu le plus d'amendements à la même étape
  const memes = dos.examens.filter((e) => !/séance/i.test(e.organe) && rangLecture(e.lecture) === rang && ((String(e.texte || '').match(/Partie\s+([IVX]+)/) || [])[1] || '') === partie);
  const fond = !seance && memes.length && Math.max(...memes.map((e) => e.total)) === ex.total;
  const libelleEtape = seance ? (seconde ? 'Seconde délibération' : 'Séance')
    : (fond ? (COMMISSIONS[ex.organe] || ex.organe) : `${ex.organe} (avis)`);
  return { ...ex, dossier: dos.uid, dossierNom: dos.nom, seance, partie, seconde, rang, fond, libelleEtape,
    lectureCourte: lectureCourte(ex.lecture), organeCourt: libelleEtape, ordre: rang * 10 + (seance ? (seconde ? 3 : 2) : (fond ? 0 : 1)) };
}

const FILTRES = {
  gouvernement: ['Gouvernement', I.hemi, (a) => /gouvernement/i.test(a.aut)],
  rapporteurs: ['Rapporteurs', I.rapp, (a) => /rapporteur/i.test(a.aut)],
  adoptes: ['Adoptés', I.ok, (a) => a.sort === 'Adopté'],
  irrecevables: ['Irrecevables', I.no, (a) => a.etat.startsWith('Irrecevable')],
  adiscuter: ['À discuter', I.bulle, (a) => a.etat === 'A discuter'],
  redeposes: ['Déjà déposés avant', I.refresh, (a) => D.precedents.has(a.uid)],
};

function selectionRubrique(r) {
  const [type, val] = r.split(':');
  const tous = () => [...D.amdts.values()];
  switch (type) {
    case 'tous': return tous();
    case 'suivis': return [...etatLocal.suivis].map((u) => D.amdts.get(u)).filter(Boolean);
    case 'dossier': return tous().filter((a) => a.dossier === val);
    case 'examen': return (D.parExamen.get(val) || []).map((u) => D.amdts.get(u)).filter(Boolean);
    case 'lecture': { const [dl, rg] = val.split('|'); return tous().filter((a) => a.dossier === dl && String(a.rang) === rg); }
    case 'partie': { const [dl, rg, pt] = val.split('|'); return tous().filter((a) => a.dossier === dl && String(a.rang) === rg && a.partie === pt); }
    case 'filtre': return tous().filter(FILTRES[val][2]);
    case 'encours': return [];
    default: return tous();
  }
}
function titreRubrique(r) {
  const [type, val] = r.split(':');
  if (type === 'dossier') return (D.index?.dossiers.find((d) => d.uid === val) || {}).nom || 'Dossier';
  if (type === 'examen') { const ex = D.examens.get(val); return ex ? [ex.dossierNom, ex.lectureCourte, ex.partie ? 'partie ' + ex.partie : '', ex.libelleEtape].filter(Boolean).join(' · ') : 'Examen'; }
  if (type === 'lecture' || type === 'partie') {
    const [dl, rg, pt] = val.split('|');
    const nom = (D.index?.dossiers.find((d) => d.uid === dl) || {}).nom || '';
    return [nom, lectureCourte({ 1: '1re lecture', 2: 'CMP', 3: 'Nouvelle lecture', 4: 'Lecture définitive' }[rg] || ''), pt ? 'partie ' + pt : ''].filter(Boolean).join(' · ');
  }
  if (type === 'filtre') return FILTRES[val][0];
  if (type === 'encours') return 'Textes en cours';
  return { tous: 'Tous', suivis: 'Suivis' }[type] || 'Tous';
}
const ARTICLE_TRI = (art) => { const m = String(art).match(/(\d+)/); return m ? Number(m[1]) : 1e6; };
const etapeTri = (a) => { const ex = D.examens.get(a.examen); return `${a.dossierNom}|${String(ex ? ex.ordre : 99).padStart(3, '0')}|${a.partie || ''}`; };
const parArticle = (x, y) => ARTICLE_TRI(x) - ARTICLE_TRI(y) || String(x).localeCompare(String(y), 'fr', { numeric: true });
const parTexte = (x, y) => String(x).localeCompare(String(y), 'fr', { numeric: true });

/** Colonnes du tableau des amendements : tri, filtre (liste de valeurs ou choix fixes). */
const COLS = [
  { k: 'marques', t: '', titre: 'Marques', filtre: 'marque' },
  { k: 'texte', t: 'Texte', tri: etapeTri, val: (a) => a.texteLib },
  { k: 'place', t: 'Place', tri: (a) => a.ord ?? 1e9, num: true },
  { k: 'num', t: 'N°', tri: (a) => numTri(a.num), num: true },
  { k: 'art', t: 'Article', tri: (a) => a.art, cmp: parArticle, val: (a) => a.art || '—', ordre: parArticle },
  { k: 'aut', t: 'Auteur', tri: (a) => a.aut.replace(/^(MM\.|Mmes|M\.|Mme)\s/, ''), val: (a) => a.aut || '—' },
  { k: 'grp', t: 'Groupe', tri: (a) => a.grp, val: (a) => a.grp || '—' },
  { k: 'statut', t: 'Sort / état', tri: (a) => statut(a), val: (a) => statut(a) || '—' },
  { k: 'ddep', t: 'Dépôt', tri: (a) => a.ddep || '', filtre: 'depot' },
  { k: 'dex', t: 'Examen', tri: (a) => a.dex || '' },
];
const COL = Object.fromEntries(COLS.map((c) => [c.k, c]));
const LISTES = ['texte', 'art', 'aut', 'grp', 'statut'];
const filtresVides = () => ({ texte: [], art: [], aut: [], grp: [], statut: [], depot: '', marque: '', cosig: false });
function normaliserFiltres(f) {
  const v = filtresVides();
  for (const k of LISTES) v[k] = Array.isArray(f?.[k]) ? f[k] : [];
  v.depot = typeof f?.depot === 'string' ? f.depot : ''; v.cosig = !!f?.cosig;
  v.marque = ['suivis', 'redeposes'].includes(f?.marque) ? f.marque : '';
  return v;
}
const filtreActif = (f, k) => (LISTES.includes(k) ? f[k].length > 0 : k === 'ddep' ? !!f.depot : k === 'marques' ? !!f.marque : false);
const filtresActifs = (f) => LISTES.some((k) => f[k].length) || !!f.depot || !!f.marque;
const MARQUES = { suivis: ['Amendements suivis (drapeau)', (a) => etatLocal.suivis.has(a.uid)], redeposes: ['Déjà déposés à une étape antérieure', (a) => D.precedents.has(a.uid)] };
const DEPOTS = { 1: "Déposés aujourd'hui", 7: 'Déposés depuis 7 jours', 30: 'Déposés depuis 30 jours' };
function isoIlYa(jours) { const d = new Date(); d.setDate(d.getDate() - (jours - 1)); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`; }

// signataires (premier signataire en tête), chargés à la demande pour le filtre des cosignatures
D.sig = new Map(); D.sigCharges = new Set(); D.sigEnCours = null;
function chargerSignataires() {
  if (D.sigEnCours) return D.sigEnCours;
  const manquants = (D.index?.dossiers || []).map((d) => d.uid).filter((u) => !D.sigCharges.has(u));
  if (!manquants.length) return Promise.resolve();
  D.sigEnCours = Promise.all(manquants.map((u) => lireJSON(`data/signataires/${u}.json`).then((f) => {
    for (const [uid, idx] of Object.entries(f.sig || {})) D.sig.set(uid, idx.map((i) => f.noms[i]));
    D.sigCharges.add(u);
  }).catch(() => D.sigCharges.add(u)))).finally(() => { D.sigEnCours = null; });
  return D.sigEnCours;
}
const signataires = (a) => D.sig.get(a.uid) || [];

/** Applique les filtres de l'onglet ; `sauf` laisse de côté la colonne dont on compte les valeurs. */
function filtrer(liste, f, sauf = '') {
  const lim = f.depot && sauf !== 'ddep' ? isoIlYa(Number(f.depot)) : '';
  const ens = {}; for (const k of LISTES) ens[k] = k !== sauf && f[k].length ? new Set(f[k]) : null;
  return liste.filter((a) => (!ens.texte || ens.texte.has(a.texteLib))
    && (!ens.art || ens.art.has(a.art || '—'))
    && (!ens.grp || ens.grp.has(a.grp || '—'))
    && (!ens.statut || ens.statut.has(statut(a) || '—'))
    && (!ens.aut || (f.cosig ? signataires(a).some((n) => ens.aut.has(n)) : ens.aut.has(a.aut || '—')))
    && (!lim || (a.ddep || '') >= lim)
    && (!f.marque || sauf === 'marques' || MARQUES[f.marque][1](a)));
}
function baseOnglet(o) {
  let res = selectionRubrique(o.rubrique);
  const q = (o.recherche || '').trim().toLowerCase();
  if (q) res = res.filter((a) => [a.num, a.art, a.aut, a.grp, statut(a)].some((v) => String(v).toLowerCase().includes(q)));
  return res;
}
function listeOnglet(o) {
  const res = filtrer(baseOnglet(o), o.filtres);
  const c = COL[o.tri.col] && COL[o.tri.col].tri ? COL[o.tri.col] : COL.place; const s = o.tri.asc ? 1 : -1;
  const etape = c.k === 'place' || c.k === 'texte';
  return res.sort((a, b) => {
    let d = 0;
    if (etape) d = (c.k === 'place' ? 1 : s) * parTexte(etapeTri(a), etapeTri(b)) || (c.k === 'place' ? s : 1) * ((a.ord ?? 1e9) - (b.ord ?? 1e9));
    else { const x = c.tri(a), y = c.tri(b); d = s * (c.cmp ? c.cmp(x, y) : typeof x === 'number' ? x - y : parTexte(x, y)); }
    return d || parTexte(etapeTri(a), etapeTri(b)) || (a.ord ?? 1e9) - (b.ord ?? 1e9) || numTri(a.num) - numTri(b.num);
  });
}
function ordreLiasse(liste) {
  return [...liste].sort((a, b) => parTexte(etapeTri(a), etapeTri(b)) || (a.ord ?? 1e9) - (b.ord ?? 1e9) || numTri(a.num) - numTri(b.num));
}

// ================================================================ onglets

function nouvelOnglet(type = 'amendements', extra = {}) {
  return {
    id: Math.random().toString(36).slice(2), type, rubrique: 'encours',
    recherche: '', sel: [], ancre: null, tri: { col: 'place', asc: true }, defil: 0, filtres: filtresVides(),
    textes: { tri: { col: 'activite', asc: false }, nature: '', activite: '', suivis: false },
    lf: { rubrique: 'recherche', requete: '', portee: 'codes', resultats: [], article: null, choix: null, enCours: false, erreur: null, ouverts: [] },
    ...extra,
  };
}
let onglets = (LS.get('onglets', null) || []).filter((o) => o && o.id).map((o) => ({ ...nouvelOnglet(o.type), ...o, sel: [], defil: 0,
  filtres: normaliserFiltres(o.filtres), tri: o.tri && COL[o.tri.col] ? o.tri : { col: 'place', asc: true }, textes: { ...nouvelOnglet().textes, ...(o.textes || {}) }, lf: { ...nouvelOnglet().lf, ...(o.lf || {}), resultats: [], article: null, enCours: false, erreur: null } }));
if (!onglets.length) onglets = [nouvelOnglet()];
let actif = LS.get('actif', onglets[0].id);
if (!onglets.some((o) => o.id === actif)) actif = onglets[0].id;
// l'app s'ouvre sur le menu des textes en cours
{ const o0 = onglets.find((o) => o.id === actif); if (o0.type === 'amendements') { o0.rubrique = 'encours'; o0.recherche = ''; } }
const onglet = () => onglets.find((o) => o.id === actif);
function sauverOnglets() {
  LS.set('onglets', onglets.map((o) => ({ id: o.id, type: o.type, rubrique: o.rubrique, tri: o.tri, recherche: o.recherche, filtres: o.filtres, textes: o.textes,
    lf: { rubrique: o.lf.rubrique, requete: o.lf.requete, portee: o.lf.portee, articleID: o.lf.article?.id || o.lf.articleID || null } })));
  LS.set('actif', actif);
}
function titreOnglet(o) {
  if (o.type === 'legifrance') return o.lf.article ? `Légifrance — Article ${o.lf.article.num}` : 'Légifrance';
  if (o.rubrique === 'encours') return 'Textes en cours';
  return `Amendements — ${titreRubrique(o.rubrique)}`;
}
function ouvrirOnglet(type, extra = {}) {
  const o = nouvelOnglet(type, extra);
  onglets.push(o); actif = o.id; sauverOnglets(); rendreTout();
  return o;
}
function fermerOnglet(id) {
  if (onglets.length === 1) return;
  const i = onglets.findIndex((o) => o.id === id);
  onglets.splice(i, 1);
  if (actif === id) actif = onglets[Math.max(0, i - 1)].id;
  sauverOnglets(); rendreTout();
}

// ================================================================ rendu : squelette

function rendreTout() {
  rendreBarre(); rendreOnglets();
  const o = onglet();
  document.body.dataset.type = o.type;
  document.body.dataset.vue = o.type === 'amendements' && o.rubrique === 'encours' ? 'encours' : '';
  if (pop && (o.type !== 'amendements' || o.rubrique === 'encours')) fermerPop();
  if (o.type === 'legifrance') { rendreLFLaterale(); rendreLFMilieu(); rendreLFDetail(); }
  else if (o.rubrique === 'encours') { rendreLaterale(); rendreTextesEnCours(); $('#detail').innerHTML = ''; }
  else { rendreLaterale(); rendreMilieu(); rendreDetail(); }
  rendreBandeaux();
  document.title = titreOnglet(o);
}

function rendreBarre() {
  const o = onglet();
  const champ = $('#recherche');
  const focus = document.activeElement === champ;
  const lf = o.type === 'legifrance';
  const encours = !lf && o.rubrique === 'encours';
  $('#outils').innerHTML = `
    ${lf ? `<select id="portee" class="selecteur" aria-label="Où chercher">${Object.entries(LF.PORTEES).map(([k, [t]]) => `<option value="${k}" ${o.lf.portee === k ? 'selected' : ''}>${t}</option>`).join('')}</select>` : ''}
    <div class="espace"></div>
    ${encours ? '' : `<button class="outil texte" data-action="encours" title="Textes en cours à l'Assemblée">${icone(I.tableau, 16)}<span>Textes en cours</span></button>`}
    <button class="outil texte" data-action="legifrance" title="Rechercher dans Légifrance (⌥L)">${icone(I.livre, 17)}<span>Légifrance</span></button>
    ${lf || encours ? '' : `<button class="outil" data-action="menu-export" title="Exporter en PDF">${icone(I.pdf, 17)}</button>`}
    <button class="outil" data-action="actualiser" title="Actualiser">${D.chargement ? '<span class="rouage"></span>' : icone(I.refresh, 17)}</button>
    <button class="outil" data-action="reglages" title="Réglages">${icone(I.reglages, 17)}</button>`;
  if (!focus) {
    champ.value = lf ? o.lf.requete : o.recherche;
    champ.placeholder = lf ? 'Rechercher dans Légifrance (⏎)' : encours ? 'Rechercher un texte, un numéro…' : 'Numéro, article, auteur, groupe…';
  }
}

function rendreOnglets() {
  $('#onglets').innerHTML = onglets.map((o) => `
    <div class="onglet ${o.id === actif ? 'actif' : ''}" data-action="onglet" data-id="${o.id}" title="${esc(titreOnglet(o))}">
      ${o.type === 'legifrance' ? icone(I.livre, 13) : o.rubrique === 'encours' ? icone(I.tableau, 13) : ''}<span>${esc(titreOnglet(o))}</span>
      ${onglets.length > 1 ? `<button class="fermer" data-action="fermer-onglet" data-id="${o.id}" aria-label="Fermer l'onglet">${icone(I.fermer, 10, 'currentColor', 2.4)}</button>` : ''}
    </div>`).join('') + `
    <button class="nouvel-onglet" data-action="menu-onglet" aria-label="Nouvel onglet" title="Nouvel onglet (⌥T)">${icone(I.plus, 14, 'currentColor', 2)}</button>`;
}

function rendreBandeaux() {
  const b = [];
  if (D.erreur) b.push(`<div class="bandeau">⚠️ <span>${esc(D.erreur)}</span><button data-action="fermer-erreur" aria-label="Fermer">${icone(I.fermer, 12)}</button></div>`);
  if (exportEnCours) b.push(`<div class="bandeau">${icone(I.pdf, 16)} <span>${exportEnCours.html}</span>${exportEnCours.fini ? `<button data-action="fermer-export" aria-label="Fermer">${icone(I.fermer, 12)}</button>` : '<span class="rouage"></span>'}</div>`);
  $('#bandeaux').innerHTML = b.join('');
}

// ================================================================ amendements : barre latérale

const replis = LS.get('replis', {});
function estReplie(cle, defaut) { return cle in replis ? replis[cle] : defaut; }

function rendreLaterale() {
  const o = onglet();
  const n = (r) => selectionRubrique(r).length;
  const ligne = (r, titre, ic, { sous = '', nb = null, niveau = 0, repli = null, liasse = false } = {}) => `
    <div class="rubrique-ligne" style="padding-left:${niveau * 14}px">
      ${repli ? `<button class="replier" data-action="replier" data-cle="${esc(repli.cle)}" aria-label="${repli.ferme ? 'Déplier' : 'Replier'}">${icone(repli.ferme ? I.chevron : I.bas, 10, 'var(--sec)', 3)}</button>` : '<span class="replier"></span>'}
      <button class="rubrique ${o.rubrique === r ? 'actif' : ''}" data-action="rubrique" data-valeur="${esc(r)}" ${liasse ? 'data-menu="liasse"' : ''}>
        ${ic ? icone(ic, 15, 'var(--accent)') : ''}<span class="txt"><span>${esc(titre)}</span>${sous ? `<small>${esc(sous)}</small>` : ''}</span><span class="n">${nb ? nb.toLocaleString('fr-FR') : ''}</span>
      </button>
    </div>`;
  let h = `<div class="section">Assemblée</div>
    ${ligne('encours', 'Textes en cours', I.tableau, { nb: D.encours ? D.encours.textes.length : null })}
    <div class="section">Favoris</div>
    ${ligne('tous', 'Tous', I.tray, { nb: D.amdts.size })}
    ${ligne('suivis', 'Suivis', I.flag, { nb: n('suivis') })}
    <div class="section">Textes suivis</div>`;
  for (const dos of D.index?.dossiers || []) {
    const exs = dos.examens.map((e) => D.examens.get(e.uid)).filter(Boolean);
    const total = exs.reduce((s2, e) => s2 + (D.parExamen.get(e.uid) || []).length, 0);
    const cleDos = 'dos|' + dos.uid;
    const fermeDos = estReplie(cleDos, false);
    h += ligne('dossier:' + dos.uid, dos.nom, I.docs, { nb: total, repli: { cle: cleDos, ferme: fermeDos }, liasse: true });
    if (fermeDos) continue;
    const rangs = [...new Set(exs.map((e) => e.rang))].sort((x, y) => x - y);
    const dernier = rangs[rangs.length - 1];
    for (const rg of rangs) {
      const exsL = exs.filter((e) => e.rang === rg);
      const cleL = `lec|${dos.uid}|${rg}`;
      const fermeL = estReplie(cleL, rg !== dernier);
      h += ligne(`lecture:${dos.uid}|${rg}`, exsL[0].lectureCourte, null, { nb: n(`lecture:${dos.uid}|${rg}`), niveau: 1, repli: { cle: cleL, ferme: fermeL }, liasse: true });
      if (fermeL) continue;
      const parties = [...new Set(exsL.map((e) => e.partie))].sort();
      const avecParties = parties.filter(Boolean).length > 1;
      for (const pt of parties) {
        let niveau = 2;
        if (avecParties) {
          const cleP = `par|${dos.uid}|${rg}|${pt}`;
          const fermeP = estReplie(cleP, false);
          h += ligne(`partie:${dos.uid}|${rg}|${pt}`, pt ? `Partie ${pt}` : 'Ensemble du texte', null, { nb: n(`partie:${dos.uid}|${rg}|${pt}`), niveau: 2, repli: { cle: cleP, ferme: fermeP }, liasse: true });
          if (fermeP) continue;
          niveau = 3;
        }
        const etapes = exsL.filter((e) => e.partie === pt).sort((x, y) => x.ordre - y.ordre || y.total - x.total);
        const avis = etapes.filter((e) => !e.seance && !e.fond);
        const cleAvis = `avis|${dos.uid}|${rg}|${pt}`;
        const fermeAvis = estReplie(cleAvis, true);
        for (const ex of etapes) {
          if (!ex.seance && !ex.fond && avis.length > 1) {
            if (ex !== avis[0]) continue;
            // plusieurs commissions saisies pour avis : regroupées sous une ligne dépliable
            h += `<div class="rubrique-ligne" style="padding-left:${niveau * 14}px">
              <button class="replier" data-action="replier" data-cle="${esc(cleAvis)}" aria-label="${fermeAvis ? 'Déplier' : 'Replier'}">${icone(fermeAvis ? I.chevron : I.bas, 10, 'var(--sec)', 3)}</button>
              <button class="rubrique groupe-avis" data-action="replier" data-cle="${esc(cleAvis)}" aria-label="${fermeAvis ? 'Déplier' : 'Replier'}">${icone(I.cion, 15, 'var(--accent)')}<span class="txt"><span>Pour avis</span></span><span class="n">${avis.reduce((t, e) => t + (D.parExamen.get(e.uid) || []).length, 0).toLocaleString('fr-FR')}</span></button></div>`;
            if (!fermeAvis) for (const av of avis) h += ligne('examen:' + av.uid, av.organe, null, { nb: (D.parExamen.get(av.uid) || []).length, niveau: niveau + 1, liasse: true });
            continue;
          }
          h += ligne('examen:' + ex.uid, ex.seance ? ex.libelleEtape : 'Commission', ex.seance ? I.hemi : I.cion,
            { sous: ex.seance ? '' : (ex.fond ? ex.organe : `${ex.organe} · avis`), nb: (D.parExamen.get(ex.uid) || []).length, niveau, liasse: true });
        }
      }
    }
  }
  h += '<div class="section">Filtres</div>' + Object.entries(FILTRES).map(([k, [t, ic]]) => ligne('filtre:' + k, t, ic, { nb: n('filtre:' + k) })).join('');
  const maj = D.index ? new Date(D.index.maj) : null;
  h += `<div class="pied">${maj ? `Collecte : ${dateRelative(maj)}${memeJour(maj, new Date()) ? '' : ' ' + heure(maj)}` : (R.depot || R.base ? 'Chargement…' : 'Dépôt non configuré')}${D.majLocale ? `<br>Actualisé à ${heure(D.majLocale)}` : ''}<br><span class="discret">Clic droit sur un texte, une lecture ou une étape : exporter la liasse</span></div>`;
  $('#laterale').innerHTML = h;
}

// ================================================================ amendements : liste ou tableau (virtualisés)

let courante = [];
const HAUTEUR = 28;

function enteteColonne(o, c) {
  if (c.k === 'marques') {
    const actif = filtreActif(o.filtres, 'marques');
    return `<button class="col-tete ${actif ? 'filtre' : ''}" data-action="col-menu" data-col="marques" aria-label="Filtrer : suivis, déjà déposés" title="Filtrer : suivis, déjà déposés">${icone('M4 5h16l-6 7v6l-4 2v-8z', 12, 'currentColor', 2)}</button>`;
  }
  const trie = o.tri.col === c.k; const actif = filtreActif(o.filtres, c.k);
  return `<button class="col-tete ${trie ? 'tri' : ''} ${actif ? 'filtre' : ''}" data-action="col-menu" data-col="${c.k}" aria-haspopup="menu">
    <span>${c.t}</span>${trie ? `<i>${o.tri.asc ? '▲' : '▼'}</i>` : ''}${actif ? icone('M4 5h16l-6 7v6l-4 2v-8z', 11, 'currentColor', 2.2) : ''}</button>`;
}

function rendreMilieu() {
  const o = onglet();
  const base = baseOnglet(o);
  courante = listeOnglet(o);
  $('#milieu').className = 'large';
  $('#milieu').innerHTML = `
    <div class="entete-liste">
      <div><h2>${esc(titreRubrique(o.rubrique))}</h2><small>${pluriel(courante.length, 'amendement')}${courante.length !== base.length ? ` sur ${base.length.toLocaleString('fr-FR')}` : ''}${o.sel.length > 1 ? ` · ${o.sel.length} sélectionnés` : ''}</small></div>
      <div class="actions-liste">${filtresActifs(o.filtres) ? '<button class="lien" data-action="filtres-reinit">Effacer les filtres</button>' : ''}
      <button class="outil" data-action="tout-lu" title="Tout marquer comme lu">${icone(I.envOpen, 18)}</button></div>
    </div>
    <div class="ligne-tableau entete">${COLS.map((c) => enteteColonne(o, c)).join('')}</div>
    <div id="defil" class="defil" tabindex="0"><div id="espaceur" style="height:${courante.length * HAUTEUR}px;position:relative"></div>
      ${courante.length ? '' : `<div class="vide">${o.recherche || filtresActifs(o.filtres) ? 'Aucun amendement ne correspond' : (D.amdts.size ? 'Aucun amendement' : (D.chargement ? 'Chargement…' : 'Aucune donnée pour le moment'))}</div>`}
    </div>`;
  const defil = $('#defil');
  defil.scrollTop = o.defil || 0;
  defil.addEventListener('scroll', () => { o.defil = defil.scrollTop; rendreLignes(); }, { passive: true });
  rendreLignes();
  if (pop) rendrePop();
}

// ---- menu d'une colonne : tri et filtre
let pop = null;   // { col, q, x, y }
function ouvrirPop(col, ancre) {
  const r = ancre.getBoundingClientRect();
  pop = { col, q: '', x: Math.min(r.left, innerWidth - 300), y: r.bottom + 4 };
  if (col === 'aut' && onglet().filtres.cosig) chargerSignataires().then(() => { if (pop) { rendreMilieu(); } });
  rendrePop();
  $('#pop-q')?.focus();
}
function fermerPop() { pop = null; $('#pop')?.remove(); }
function valeursColonne(o, c) {
  const base = filtrer(baseOnglet(o), o.filtres, c.k);
  const comptes = new Map();
  const plus = (v) => comptes.set(v, (comptes.get(v) || 0) + 1);
  if (c.k === 'aut' && o.filtres.cosig) { for (const a of base) for (const n of signataires(a)) plus(n); }
  else for (const a of base) plus(c.val(a));
  for (const v of o.filtres[c.k]) if (!comptes.has(v)) comptes.set(v, 0);
  const vals = [...comptes.keys()];
  if (c.k === 'texte') vals.sort((x, y) => parTexte(x, y));
  else if (c.k === 'aut' || c.k === 'grp' || c.k === 'statut') vals.sort((x, y) => comptes.get(y) - comptes.get(x) || parTexte(x, y));
  else vals.sort(c.ordre || parTexte);
  return { vals, comptes, base };
}
function rendrePop() {
  const o = onglet(); const c = COL[pop.col]; const f = o.filtres;
  let el = $('#pop');
  if (!el) { el = document.createElement('div'); el.id = 'pop'; el.className = 'pop'; el.setAttribute('role', 'menu'); document.body.appendChild(el); }
  const coche = (on) => `<span class="coche">${on ? icone('M5 12l5 5 9-11', 12, 'currentColor', 2.6) : ''}</span>`;
  let h = '';
  if (c.tri) {
    const [up, down] = c.k === 'ddep' || c.k === 'dex' ? ['Plus ancien d’abord', 'Plus récent d’abord'] : c.num || c.k === 'art' || c.k === 'place' || c.k === 'texte' ? ['Croissant (1 → 9)', 'Décroissant (9 → 1)'] : ['De A à Z', 'De Z à A'];
    h += `<div class="pop-titre">Trier</div>
      <button role="menuitemradio" aria-checked="${o.tri.col === c.k && o.tri.asc}" data-action="pop-tri" data-sens="1">${coche(o.tri.col === c.k && o.tri.asc)}${up}</button>
      <button role="menuitemradio" aria-checked="${o.tri.col === c.k && !o.tri.asc}" data-action="pop-tri" data-sens="0">${coche(o.tri.col === c.k && !o.tri.asc)}${down}</button>`;
    if (c.k === 'place') h += '<p class="pop-aide">Place dans l’ordre de discussion de la liasse (ordre de passage), étape par étape.</p>';
  }
  if (c.k === 'marques') {
    h += `<div class="pop-titre">Afficher seulement</div>${Object.entries(MARQUES).map(([k, [t]]) => `<button role="menuitemradio" aria-checked="${f.marque === k}" data-action="pop-marque" data-valeur="${k}">${coche(f.marque === k)}${t}</button>`).join('')}`;
  } else if (c.k === 'ddep') {
    h += `<hr><div class="pop-titre">Filtrer</div>${Object.entries(DEPOTS).map(([k, t]) => `<button role="menuitemradio" aria-checked="${f.depot === k}" data-action="pop-depot" data-valeur="${k}">${coche(f.depot === k)}${t}</button>`).join('')}`;
  } else if (c.val) {
    const { vals, comptes, base } = valeursColonne(o, c);
    const q = pop.q.trim().toLowerCase();
    const visibles = vals.filter((v) => !q || String(v).toLowerCase().includes(q));
    h += `${c.tri ? '<hr>' : ''}<div class="pop-titre">Filtrer${f[c.k].length ? ` · ${f[c.k].length} choisi${f[c.k].length > 1 ? 's' : ''}` : ''}</div>`;
    if (c.k === 'aut') {
      const connus = base.filter((a) => D.sig.has(a.uid)).length;
      h += `<div class="segments pop-seg" role="group" aria-label="Signatures prises en compte">
          <button data-action="pop-cosig" data-valeur="0" class="${f.cosig ? '' : 'actif'}">Premier signataire</button>
          <button data-action="pop-cosig" data-valeur="1" class="${f.cosig ? 'actif' : ''}">Toutes signatures</button></div>
        ${f.cosig ? `<p class="pop-aide">${D.sigEnCours ? 'Chargement des cosignataires…' : `Premier signataire ou cosignataire. Signataires connus pour ${connus.toLocaleString('fr-FR')} amendements sur ${base.length.toLocaleString('fr-FR')} (textes déjà copiés).`}</p>` : ''}`;
    }
    h += `<input id="pop-q" class="champ petit" type="search" placeholder="${c.k === 'aut' ? 'Nom du député…' : 'Rechercher…'}" value="${esc(pop.q)}" aria-label="Rechercher une valeur">
      <div class="pop-liste">${visibles.slice(0, 400).map((v) => { const on = f[c.k].includes(v); return `<button role="menuitemcheckbox" aria-checked="${on}" data-action="pop-val" data-valeur="${esc(v)}">${coche(on)}<span class="pop-val">${esc(v)}</span><span class="n">${(comptes.get(v) || 0).toLocaleString('fr-FR')}</span></button>`; }).join('') || '<p class="pop-aide">Aucune valeur</p>'}
      ${visibles.length > 400 ? `<p class="pop-aide">${visibles.length - 400} autres : précisez la recherche.</p>` : ''}</div>`;
  }
  if (filtreActif(f, c.k)) h += `<hr><button data-action="pop-effacer">${coche(false)}Tout afficher</button>`;
  const focus = document.activeElement?.id === 'pop-q'; const pos = focus ? document.activeElement.selectionStart : 0;
  el.innerHTML = h;
  el.style.left = `${Math.max(8, pop.x)}px`; el.style.top = `${pop.y}px`;
  el.style.maxHeight = `${innerHeight - pop.y - 12}px`;
  if (focus) { const q = $('#pop-q'); q.focus(); q.setSelectionRange(pos, pos); }
}
function changerFiltres(o) { o.defil = 0; o.sel = []; sauverOnglets(); rendreMilieu(); rendreDetail(); }

function rendreLignes() {
  const o = onglet(); const defil = $('#defil'); if (!defil || o.rubrique === 'encours') return;
  const h = HAUTEUR;
  const debut = Math.max(0, Math.floor(defil.scrollTop / h) - 8);
  const fin = Math.min(courante.length, Math.ceil((defil.scrollTop + defil.clientHeight) / h) + 8);
  const sel = new Set(o.sel);
  let html = '';
  for (let i = debut; i < fin; i++) {
    const a = courante[i]; const choisi = sel.has(a.uid); const nl = estNonLu(a.uid); const suivi = etatLocal.suivis.has(a.uid);
    html += `<div class="ligne-tableau ${choisi ? 'choisi' : ''} ${i % 2 ? 'impaire' : ''}" style="top:${i * h}px;height:${h}px" data-action="choisir" data-uid="${a.uid}" data-i="${i}">
      <span class="marques">${nl ? '<i class="point"></i>' : ''}${suivi ? '<i class="drapeau"></i>' : ''}${D.precedents.has(a.uid) ? `<i class="redepot" title="Déjà déposé à une étape antérieure">${icone(I.versions, 10, 'currentColor', 2.6)}</i>` : ''}</span>
      <span title="${esc(a.texteLib)}">${esc(a.texteLib)}</span><span class="sec chiffre">${a.ord != null ? a.ord + 1 : '—'}</span><span class="${nl ? 'gras' : ''}">${esc(a.num)}</span>
      <span title="${esc(a.art)}">${esc(a.art)}</span><span title="${esc(a.aut)}">${esc(a.aut)}</span>
      <span class="sec" title="${esc(a.grp)}">${esc(a.grp)}</span><span>${etiquette(statut(a))}</span><span class="sec">${jourCourt(a.ddep)}</span><span class="sec">${a.dex ? jourCourt(a.dex) : ''}</span></div>`;
  }
  const esp = $('#espaceur');
  esp.style.height = `${courante.length * h}px`;
  esp.innerHTML = html;
}

// ================================================================ textes en cours (tous les textes de l'Assemblée)

const attentes = LS.get('suivi.attente', {});   // uid -> { ajout: bool, ts } : changement envoyé, collecte pas encore passée
function etatSuiviTexte(t) {
  const dansIndex = !!D.index?.dossiers.some((d) => d.uid === t.uid);
  const att = attentes[t.uid];
  if (att && Date.now() - att.ts < 6 * 3600e3 && att.ajout !== dansIndex) return { suivi: att.ajout, attente: true };
  if (att) { delete attentes[t.uid]; LS.set('suivi.attente', attentes); }
  return { suivi: dansIndex || (t.suivi && !att), attente: false };
}
function etapeTexte(t) {
  const exs = (t.examens || []).filter((e) => e.j30 > 0);
  if (!exs.length) return { libelle: t.total ? 'Pas de dépôt depuis 30 jours' : '—', ordre: 0 };
  const cle = (e) => rangLecture(e.lecture) * 10 + (/séance/i.test(e.organe) ? 2 : 0);
  const e = exs.sort((x, y) => cle(y) - cle(x) || y.j30 - x.j30)[0];
  const partie = (String(e.texte).match(/Partie\s+([IVX]+)/) || [])[1];
  const lieu = /séance/i.test(e.organe) ? 'Séance' : `Commission (${e.organe})`;
  return { libelle: [lectureCourte(e.lecture), partie ? 'partie ' + partie : '', lieu].filter(Boolean).join(' · '), ordre: cle(e), autres: exs.length - 1 };
}
function nomCourt(titre) {
  return titre.replace(/^Projet de loi de financement de la sécurité sociale pour/i, 'PLFSS').replace(/^Projet de loi de finances rectificative pour/i, 'PLFR')
    .replace(/^Projet de loi de finances pour/i, 'PLF').replace(/^Projet de loi de financement rectificative de la sécurité sociale pour/i, 'PLFRSS');
}
const COLONNES_TEXTES = {
  titre: (t) => t.titre, nature: (t) => t.nature || '', etape: (t) => t.etape.ordre, j1: (t) => t.j1, j7: (t) => t.j7, j30: (t) => t.j30,
  adisc: (t) => t.a_discuter, total: (t) => t.total, activite: (t) => t.j1 * 1e8 + t.j7 * 1e4 + t.j30,
};
function textesFiltres(o) {
  const st = o.textes;
  let ts = (D.encours?.textes || []).map((t) => ({ ...t, ...etatSuiviTexte(t), etape: etapeTexte(t) }));
  const q = (o.recherche || '').trim().toLowerCase();
  if (q) ts = ts.filter((t) => t.titre.toLowerCase().includes(q) || t.numeros.some((n) => n === q.replace(/\D/g, '')) || (t.nature || '').toLowerCase().includes(q));
  if (st.nature) ts = ts.filter((t) => (t.nature || 'Autre') === st.nature);
  if (st.activite) ts = ts.filter((t) => t['j' + st.activite] > 0);
  if (st.suivis) ts = ts.filter((t) => t.suivi);
  const f = COLONNES_TEXTES[st.tri.col] || COLONNES_TEXTES.activite; const s = st.tri.asc ? 1 : -1;
  return ts.sort((a, b) => { const x = f(a), y = f(b); return s * (typeof x === 'number' ? x - y : String(x).localeCompare(String(y), 'fr')) || b.j30 - a.j30; });
}
let textesCourants = [];
function rendreTextesEnCours() {
  const o = onglet(); const st = o.textes;
  textesCourants = textesFiltres(o);
  const tous = D.encours?.textes || [];
  const natures = [...new Set(tous.map((t) => t.nature || 'Autre'))].sort();
  const entete = (col, titre, cls = '') => `<button data-action="trier-textes" data-valeur="${col}" class="${cls} ${st.tri.col === col ? 'tri' : ''}">${titre}${st.tri.col === col ? (st.tri.asc ? ' ▲' : ' ▼') : ''}</button>`;
  const n = (x) => x ? x.toLocaleString('fr-FR') : '<span class="ter">—</span>';
  const maj = D.encours?.maj ? new Date(D.encours.maj) : null;
  $('#milieu').className = 'large';
  $('#milieu').innerHTML = `
    <div class="entete-liste">
      <div><h2>Textes en cours</h2><small>${pluriel(textesCourants.length, 'texte')}${textesCourants.length !== tous.length ? ` sur ${tous.length}` : ''} · amendements déposés depuis 30 jours à l'Assemblée${maj ? ` · relevé ${dateRelative(maj)}${memeJour(maj, new Date()) ? '' : ' ' + heure(maj)}` : ''}</small></div>
    </div>
    <div class="filtres">
      <select class="selecteur filtre ${st.nature ? 'actif' : ''}" data-filtre-textes="nature" aria-label="Nature"><option value="">Nature</option>${natures.map((x) => `<option ${x === st.nature ? 'selected' : ''}>${esc(x)}</option>`).join('')}</select>
      <select class="selecteur filtre ${st.activite ? 'actif' : ''}" data-filtre-textes="activite" aria-label="Activité"><option value="">Activité : 30 jours</option><option value="7" ${st.activite === '7' ? 'selected' : ''}>Dépôts depuis 7 jours</option><option value="1" ${st.activite === '1' ? 'selected' : ''}>Dépôts aujourd'hui</option></select>
      <button class="puce ${st.suivis ? 'actif' : ''}" data-action="textes-suivis">Textes suivis</button>
      <span class="espace"></span>
      <span class="aide">Clic sur un texte suivi : ses amendements · sur un autre texte : le suivre</span>
    </div>
    <div class="ligne-texte entete">
      <span></span>${entete('titre', 'Texte')}${entete('etape', 'Étape la plus récente')}${entete('j1', "Aujourd'hui", 'num')}${entete('j7', '7 jours', 'num')}${entete('j30', '30 jours', 'num')}${entete('adisc', 'À discuter', 'num')}${entete('total', 'Total', 'num')}<span></span>
    </div>
    <div class="defil">${textesCourants.map((t, i) => `
      <div class="ligne-texte ${i % 2 ? 'impaire' : ''} ${t.suivi ? 'suivi' : ''}" data-action="texte" data-uid="${esc(t.uid)}">
        <button class="etoile ${t.suivi ? 'actif' : ''}" data-action="texte-suivre" data-uid="${esc(t.uid)}" title="${t.suivi ? 'Ne plus suivre' : 'Suivre ce texte'}" aria-label="${t.suivi ? 'Ne plus suivre' : 'Suivre ce texte'}">${icone(I.etoile, 15, 'currentColor', 1.8)}</button>
        <span class="titre-texte"><b title="${esc(t.titre)}">${esc(t.titre)}</b><small>${esc([t.nature, t.numeros.length ? 'n° ' + t.numeros.join(', ') : '', t.depot ? 'déposé le ' + jourLong(t.depot) : ''].filter(Boolean).join(' · '))}</small></span>
        <span class="etape-texte"><span title="${esc(t.etape.libelle)}">${esc(t.etape.libelle)}</span>${t.etape.autres ? `<small>+ ${pluriel(t.etape.autres, 'autre étape')} avec des dépôts</small>` : ''}</span>
        <span class="num ${t.j1 ? 'fort' : ''}">${n(t.j1)}</span><span class="num">${n(t.j7)}</span><span class="num">${n(t.j30)}</span><span class="num">${n(t.a_discuter)}</span><span class="num sec">${n(t.total)}</span>
        <span class="etat-texte">${t.attente ? `<span class="etiquette orange" title="Changement enregistré : il sera pris en compte à la prochaine collecte">${t.suivi ? 'Ajout en cours' : 'Retrait en cours'}</span>` : (t.suivi ? icone(I.chevron, 11, 'var(--ter)', 2.6) : '')}</span>
      </div>`).join('') || `<div class="vide">${D.encours ? 'Aucun texte ne correspond' : (D.chargement ? 'Chargement…' : 'Liste pas encore disponible : elle apparaît après la prochaine collecte.')}</div>`}
    </div>`;
}

function ouvrirTexte(uid) {
  const t = textesCourants.find((x) => x.uid === uid); if (!t) return;
  if (!t.suivi) { confirmerSuivi(t, true); return; }
  if (!D.index?.dossiers.some((d) => d.uid === uid)) {
    exportEnCours = { fini: true, html: `« ${esc(nomCourt(t.titre))} » est suivi : ses amendements apparaîtront après la collecte en cours (quelques minutes, davantage pour un gros texte).` };
    rendreBandeaux(); return;
  }
  const o = onglet(); o.rubrique = 'dossier:' + uid; o.sel = []; o.defil = 0; o.recherche = '';
  sauverOnglets(); rendreTout();
}

function confirmerSuivi(t, ajouter) {
  $('#voile')?.remove();
  const fond = document.createElement('div');
  fond.className = 'voile'; fond.id = 'voile';
  const jeton = LS.get('github.jeton', '');
  fond.innerHTML = `<div class="feuille petite" role="dialog" aria-label="${ajouter ? 'Suivre' : 'Ne plus suivre'}">
    <div class="feuille-entete"><h2>${ajouter ? 'Suivre ce texte ?' : 'Ne plus suivre ce texte ?'}</h2><button class="outil" data-action="fermer-reglages" aria-label="Fermer">${icone(I.fermer, 16)}</button></div>
    <div class="feuille-corps"><section>
      <p><b>${esc(t.titre)}</b><br><span class="sec petit">${esc([t.nature, t.numeros.length ? 'n° ' + t.numeros.join(', ') : ''].filter(Boolean).join(' · '))}${t.total ? ` · ${pluriel(t.total, 'amendement')}` : ''}</span></p>
      <p class="aide">${ajouter
        ? `Le texte est ajouté à vos textes suivis : ses amendements sont collectés toutes les 15 minutes. Une collecte est lancée tout de suite ; comptez quelques minutes${t.total > 2000 ? ', voire une demi-heure pour un texte de cette taille' : ''}.`
        : 'Le texte disparaît de vos textes suivis à la prochaine collecte. Les amendements déjà collectés ne sont plus affichés.'}</p>
      ${jeton ? '' : '<p class="aide attention">Il faut un jeton GitHub (Réglages › Dépôt GitHub) pour modifier les textes suivis.</p>'}
    </section></div>
    <div class="feuille-pied"><span id="r-message" class="aide"></span><button class="bouton secondaire" data-action="fermer-reglages">Annuler</button>
      ${jeton ? `<button class="bouton" data-action="confirmer-suivi" data-uid="${esc(t.uid)}" data-ajout="${ajouter ? 1 : 0}">${ajouter ? 'Suivre' : 'Ne plus suivre'}</button>` : '<button class="bouton" data-action="reglages">Ouvrir les Réglages</button>'}</div>
  </div>`;
  document.body.appendChild(fond);
}

async function modifierSuivi(uid, ajouter) {
  const t = (D.encours?.textes || []).find((x) => x.uid === uid);
  const msg = $('#r-message');
  try {
    msg.textContent = 'Enregistrement sur GitHub…';
    const actuel = await api(`contents/config.json?ref=${R.branche}`);
    const cfg = JSON.parse(decodeURIComponent(escape(atob(actuel.content.replace(/\n/g, '')))));
    cfg.dossiers = cfg.dossiers || [];
    if (ajouter && !cfg.dossiers.some((d) => d.uid === uid)) cfg.dossiers.push({ uid, nom: nomCourt(t ? t.titre : uid) });
    if (!ajouter) cfg.dossiers = cfg.dossiers.filter((d) => d.uid !== uid);
    const contenu = JSON.stringify(cfg, null, 2) + '\n';
    await api('contents/config.json', { method: 'PUT', body: JSON.stringify({ message: `${ajouter ? 'Suivre' : 'Ne plus suivre'} : ${t ? nomCourt(t.titre) : uid} (depuis l'app web)`, content: btoa(unescape(encodeURIComponent(contenu))), sha: actuel.sha, branch: R.branche }) });
    attentes[uid] = { ajout: ajouter, ts: Date.now() }; LS.set('suivi.attente', attentes);
    await api('actions/workflows/collecte.yml/dispatches', { method: 'POST', body: JSON.stringify({ ref: R.branche }) }).catch(() => null);
    $('#voile')?.remove();
    exportEnCours = { fini: true, html: ajouter ? 'Texte ajouté. Une collecte est lancée : ses amendements arrivent dans quelques minutes.' : 'Texte retiré. Il disparaîtra après la prochaine collecte.' };
    rendreTout();
  } catch (e) { msg.textContent = e.message; }
}

// ================================================================ amendements : volet de lecture

let detailCourant = null;

function rendreDetail() {
  const o = onglet();
  const zone = $('#detail');
  if (o.sel.length > 1) {
    detailCourant = null;
    zone.innerHTML = `<div class="vide grand">${icone(I.pdf, 40, 'var(--sec)', 1.4)}<h3>${o.sel.length} amendements sélectionnés</h3>
      <p>Exportez-les en un seul PDF officiel, dans l'ordre de la liste.</p><button class="bouton" data-action="export-selection">Exporter la sélection en PDF</button></div>`;
    return;
  }
  const a = D.amdts.get(o.sel[0]);
  if (!a) {
    detailCourant = null;
    zone.innerHTML = `<div class="vide grand">${icone(I.doc, 40, 'var(--sec)', 1.4)}<h3>${R.depot || R.base ? 'Aucun amendement sélectionné' : 'Bienvenue'}</h3>
      ${R.depot || R.base ? '' : '<p>Ouvrez les Réglages pour indiquer votre dépôt GitHub.</p><button class="bouton" data-action="reglages">Ouvrir les Réglages</button>'}</div>`;
    return;
  }
  detailCourant = a.uid;
  const t = D.textes.get(a.uid);
  const pret = t && !(t instanceof Promise);
  zone.innerHTML = `
    <div class="barre-detail">
      <button class="outil" data-action="suivre" title="${etatLocal.suivis.has(a.uid) ? 'Ne plus suivre' : 'Suivre (drapeau)'}">${icone(I.flag, 17, etatLocal.suivis.has(a.uid) ? '#FF9500' : 'currentColor')}</button>
      <button class="outil" data-action="basculer-lu" title="${estNonLu(a.uid) ? 'Marquer comme lu' : 'Marquer comme non lu'}">${icone(estNonLu(a.uid) ? I.envOpen : I.env, 17)}</button>
      <a class="outil" href="https://www.assemblee-nationale.fr/dyn/opendata/${a.uid}.pdf" target="_blank" rel="noopener" title="PDF officiel">${icone(I.pdf, 17)}</a>
      <a class="outil" href="${esc(a.url)}" target="_blank" rel="noopener" title="Ouvrir sur le site de l'Assemblée">${icone(I.boussole, 17)}</a>
    </div>
    <div class="lecture">
      <div class="entete-amdt">
        ${pastille(a, 44)}
        <div class="infos">
          <div class="l1"><b>${esc(a.aut)}</b><span>${jourLong(a.ddep)}</span></div>
          ${a.grp ? `<div class="sec">${esc(a.grp)}</div>` : ''}
          <div class="titre-amdt">Amendement n° ${esc(a.num)} · ${esc(a.art)}</div>
          <div class="meta"><span>${esc(a.texteLib)}</span>${etiquette(statut(a))}${a.sort && a.dex ? `<span class="ter">examiné le ${jourLong(a.dex)}</span>` : ''}</div>
        </div>
      </div>
      <div class="texte-amdt">${historiqueDepot(a)}${pret ? corpsTexte(a, t) : '<p class="sec">Chargement du texte…</p>'}</div>
    </div>`;
  if (!pret) texteDe(a).then(() => { if (detailCourant === a.uid) rendreDetail(); });
}

/** Versions antérieures (commission, lecture précédente) et redépôts ultérieurs du même amendement. */
function historiqueDepot(a) {
  const prendre = (lst, sens) => (lst || []).map(([u, sc]) => [D.amdts.get(u), sc, sens]).filter((x) => x[0]);
  const lignes = [...prendre(D.precedents.get(a.uid), 'avant'), ...prendre(D.suites.get(a.uid), 'apres')]
    .sort((x, y) => (x[0].rang * 10 + (x[0].ordre || 0)) - (y[0].rang * 10 + (y[0].ordre || 0)));
  if (!lignes.length) return '';
  return `<h4>Historique du dépôt</h4><div class="refs">${lignes.map(([b, sc, sens]) => `
    <button class="ref-ligne" data-action="aller" data-uid="${esc(b.uid)}" title="Ouvrir cet amendement">
      ${icone(sens === 'avant' ? I.versions : I.chevron, 15, 'var(--accent)')}
      <span><b>${sens === 'avant' ? 'Déjà déposé' : 'Redéposé'}</b> · n° ${esc(b.num)} — ${esc([b.lectureCourte, b.partie ? 'partie ' + b.partie : '', b.etape].filter(Boolean).join(' · '))}${b.aut !== a.aut ? ` · par ${esc(b.aut)}` : ''}</span>
      ${etiquette(statut(b))}<span class="ter petit">${sc >= 0.95 ? 'identique' : `${Math.round(sc * 100)} % proche`}</span>
    </button>`).join('')}</div>`;
}

function allerA(uid) {
  const a = D.amdts.get(uid); const o = onglet(); if (!a) return;
  o.rubrique = 'examen:' + a.examen; o.recherche = ''; o.filtres = filtresVides(); o.sel = [uid]; o.defil = 0;
  marquerLu(uid); sauverOnglets(); rendreTout();
  const i = courante.findIndex((x) => x.uid === uid);
  const defil = $('#defil');
  if (i >= 0 && defil) { defil.scrollTop = Math.max(0, i * HAUTEUR - defil.clientHeight / 3); rendreLignes(); }
}

function avecLiens(texte) {
  const refs = LF.extraire(texte);
  let html = ''; let pos = 0;
  const src = texte.replace(/’/g, "'");
  for (const r of refs) {
    if (r.debut < pos) continue;
    html += esc(texte.slice(pos, r.debut)) + `<a href="#" class="ref" data-action="ref" data-ref="${esc(JSON.stringify(r))}">${esc(texte.slice(r.debut, r.fin))}</a>`;
    pos = r.fin;
  }
  void src;
  return (html + esc(texte.slice(pos))).split('\n\n').map((p) => `<p>${p}</p>`).join('');
}

function corpsTexte(a, t) {
  if (t.absent) {
    return `<p class="sec">Le texte de cet amendement n'est pas encore copié par la collecte (remplissage progressif, quelques heures au plus).</p>
      <p><a href="https://www.assemblee-nationale.fr/dyn/opendata/${a.uid}.pdf" target="_blank" rel="noopener">Ouvrir le PDF officiel</a> · <a href="${esc(a.url)}" target="_blank" rel="noopener">Voir sur le site de l'Assemblée</a></p>`;
  }
  const refs = LF.distinctes([t.disp, t.exp]);
  return `
    ${refs.length ? `<h4>Droit cité</h4><div class="refs">${refs.map((r) => `<button class="ref-ligne" data-action="ref" data-ref="${esc(JSON.stringify(r))}">${icone(r.type === 'article' ? I.livre : I.docs, 15, 'var(--accent)')}<span>${esc(r.libelle)}</span>${icone(I.chevron, 10, 'var(--ter)', 3)}</button>`).join('')}</div>` : ''}
    ${t.disp ? `<h4>Dispositif</h4>${avecLiens(t.disp)}` : ''}
    ${t.exp ? `<h4>Exposé sommaire</h4>${avecLiens(t.exp)}` : ''}
    ${t.sig ? `<h4>${t.nbCosig ? `Signataires (${t.nbCosig + 1})` : 'Signataire'}</h4><p class="sec petit">${esc(t.sig)}</p>` : ''}`;
}

// ================================================================ aperçu d'une référence (bulle)

async function afficherReference(r, ancre) {
  fermerBulle();
  const b = document.createElement('div');
  b.className = 'bulle'; b.id = 'bulle';
  b.innerHTML = `<h4>${esc(r.libelle)}</h4><div class="contenu"><p class="sec">${LF.Identifiants.configure ? 'Chargement…' : 'Ajoutez vos identifiants PISTE (Réglages › Légifrance) pour lire le texte ici.'}</p></div>
    <div class="actions"><button class="bouton secondaire" data-action="ref-onglet">Ouvrir dans un onglet Légifrance</button>
    <a class="bouton secondaire" target="_blank" rel="noopener" href="${esc(LF.urlRechercheReference(r))}">legifrance.gouv.fr</a></div>`;
  document.body.appendChild(b);
  const rect = ancre.getBoundingClientRect();
  b.style.left = `${Math.max(12, Math.min(innerWidth - 492, rect.left))}px`;
  b.style.top = `${Math.min(innerHeight - 380, rect.bottom + 8)}px`;
  b.dataset.ref = JSON.stringify(r);
  if (!LF.Identifiants.configure) return;
  try {
    if (r.type === 'article') {
      const art = await LF.trouverArticle(r.code, r.numero);
      if ($('#bulle') !== b) return;
      b.querySelector('.contenu').innerHTML = `<p class="petit"><b class="${art.etat.toUpperCase().startsWith('VIGUEUR') ? 'ok' : 'attention'}">${esc(LF.libelleEtat(art.etat))}</b>${art.debut ? ` <span class="sec">depuis le ${dateLongue(art.debut)}</span>` : ''}</p><div class="article-texte">${art.texte.split('\n\n').map((p) => `<p>${esc(p)}</p>`).join('')}</div>`;
      b.querySelector('a.bouton').href = LF.urlArticleSite(art.id, art.titreTexte);
      b.dataset.article = art.id;
    } else {
      const loi = await LF.trouverLoi(r.numero);
      if ($('#bulle') !== b) return;
      b.querySelector('.contenu').innerHTML = `<p>${esc(loi.titre)}</p>`;
      b.querySelector('a.bouton').href = LF.urlTexteSite(loi.id);
    }
  } catch (e) {
    if ($('#bulle') === b) b.querySelector('.contenu').innerHTML = `<p class="sec">${esc(e.message)}</p>`;
  }
}
function fermerBulle() { const b = $('#bulle'); if (b) b.remove(); }

// ================================================================ Légifrance

function rendreLFLaterale() {
  const o = onglet(); const lf = o.lf;
  const filtre = (lf.filtreCodes || '').toLowerCase();
  const fav = LS.get('lf.favoris', []);
  const ligne = (r, titre, ic, n) => `<button class="rubrique ${lf.rubrique === r ? 'actif' : ''}" data-action="lf-rubrique" data-valeur="${esc(r)}">${icone(ic, 16, 'var(--accent)')}<span class="txt"><span>${esc(titre)}</span></span><span class="n">${n || ''}</span></button>`;
  $('#laterale').innerHTML = `
    ${ligne('recherche', 'Recherche', I.search)}${ligne('favoris', 'Favoris', I.etoile, fav.length)}${ligne('historique', 'Consultés', I.clock)}
    <div class="section">Codes</div>
    <input id="filtre-codes" class="champ petit" placeholder="Filtrer les codes" value="${esc(lf.filtreCodes || '')}">
    ${[...LF.CODES].sort((a, b) => a.localeCompare(b, 'fr')).filter((c) => !filtre || c.toLowerCase().includes(filtre)).map((c) => ligne('code:' + c, c, I.code)).join('')}`;
}

function rendreLFMilieu() {
  const o = onglet(); const lf = o.lf;
  const zone = $('#milieu'); zone.className = '';
  if (!LF.Identifiants.configure) {
    zone.innerHTML = `<div class="vide grand">${icone(I.livre, 40, 'var(--sec)', 1.4)}<h3>Connecter Légifrance</h3><p>Ajoutez vos identifiants PISTE (gratuits) dans Réglages › Légifrance pour consulter les textes ici. En attendant, la recherche s'ouvre sur legifrance.gouv.fr.</p><button class="bouton" data-action="reglages">Ouvrir les Réglages</button></div>`;
    return;
  }
  const r = lf.rubrique;
  if (r.startsWith('code:')) {
    const nom = r.slice(5);
    const table = lf.tables?.[nom];
    zone.innerHTML = `<div class="entete-liste"><div><h2>${esc(nom)}</h2><small>Plan du code</small></div></div>
      <div class="defil arbre">${table ? arbre(table, lf) : (lf.enCours ? '<p class="vide">Chargement du plan…</p>' : `<p class="vide">${esc(lf.erreur || 'Plan indisponible.')}</p>`)}</div>`;
    return;
  }
  const liste = r === 'favoris' ? LS.get('lf.favoris', []) : r === 'historique' ? LS.get('lf.historique', []) : lf.resultats;
  const titre = { recherche: 'Recherche', favoris: 'Favoris', historique: 'Consultés' }[r];
  const vide = r === 'recherche' ? (lf.enCours ? 'Recherche…' : (lf.erreur || 'Tapez une recherche puis ⏎ : mots-clés, « L162-1-7 », « 1609 nonies C »…')) : r === 'favoris' ? "Aucun favori : utilisez l'étoile d'un article." : 'Aucun article consulté.';
  zone.innerHTML = `<div class="entete-liste"><div><h2>${titre}</h2><small>${liste.length ? pluriel(liste.length, 'résultat') : (r === 'recherche' && lf.requete ? `« ${esc(lf.requete)} »` : '')}</small></div></div>
    <div class="defil">${liste.length ? liste.map((x) => `
      <div class="resultat ${lf.choix === x.id ? 'choisi' : ''}" data-action="lf-choisir" data-id="${esc(x.id)}" data-article="${x.estArticle ? 1 : 0}" data-titre="${esc(x.titre)}">
        ${icone(x.estArticle ? I.doc : I.docs, 16)}
        <div><b>${esc(x.num ? 'Article ' + x.num : x.titre)}</b>${x.num ? `<div>${esc(x.titre)}</div>` : ''}${x.section ? `<div class="sec petit">${esc(x.section)}</div>` : ''}${x.extrait ? `<div class="sec petit extrait">${esc(x.extrait)}</div>` : ''}</div>
      </div>`).join('') : `<p class="vide">${esc(vide)}</p>`}</div>`;
}

function arbre(noeuds, lf) {
  return '<ul>' + noeuds.map((n) => {
    if (n.articleID) return `<li><button class="feuille ${lf.choix === n.articleID ? 'choisi' : ''} ${n.abroge ? 'abroge' : ''}" data-action="lf-choisir" data-id="${esc(n.articleID)}" data-article="1">${esc(n.titre)}</button></li>`;
    const ouvert = lf.ouverts.includes(n.id);
    return `<li><button class="noeud" data-action="lf-deplier" data-id="${esc(n.id)}">${icone(ouvert ? I.bas : I.chevron, 10, 'var(--sec)', 3)}<span>${esc(n.titre)}</span></button>${ouvert && n.enfants.length ? arbre(n.enfants, lf) : ''}</li>`;
  }).join('') + '</ul>';
}

function rendreLFDetail() {
  const o = onglet(); const art = o.lf.article; const zone = $('#detail');
  if (!art) {
    zone.innerHTML = `<div class="vide grand">${icone(I.livre, 40, 'var(--sec)', 1.4)}<h3>${o.lf.chargementArticle ? "Chargement de l'article…" : 'Aucun article sélectionné'}</h3><p>Recherchez un article ou parcourez un code.</p></div>`;
    return;
  }
  const fav = LS.get('lf.favoris', []).some((f) => f.id === art.id);
  const vigueur = art.etat.toUpperCase().startsWith('VIGUEUR');
  zone.innerHTML = `
    <div class="barre-detail">
      ${art.versions.length > 1 ? `<select class="selecteur" data-action="lf-version" aria-label="Versions">${art.versions.map((v) => `<option value="${esc(v.id)}" ${v.id === art.id ? 'selected' : ''}>${v.fin ? `Du ${dateLongue(v.debut)} au ${dateLongue(v.fin)}` : `Depuis le ${dateLongue(v.debut)}`}${v.etat.toUpperCase().startsWith('VIGUEUR') ? ' (en vigueur)' : ''}</option>`).join('')}</select>` : ''}
      <button class="outil" data-action="lf-favori" title="Favori">${icone(I.etoile, 17, fav ? '#E0A800' : 'currentColor')}</button>
      <button class="outil" data-action="lf-copier" title="Copier la référence et le texte">${icone(I.copier, 17)}</button>
      <a class="outil" href="${esc(LF.urlArticleSite(art.id, art.titreTexte))}" target="_blank" rel="noopener" title="Ouvrir sur legifrance.gouv.fr">${icone(I.boussole, 17)}</a>
    </div>
    <div class="lecture">
      ${art.titreTexte ? `<div class="sec">${esc(art.titreTexte)}</div>` : ''}
      <h1 class="titre-article">Article ${esc(art.num)}</h1>
      <div class="meta">${art.etat ? `<span class="etiquette ${vigueur ? 'vert' : 'orange'}">${esc(LF.libelleEtat(art.etat))}</span>` : ''}${art.debut ? `<span class="sec">${art.fin ? `Du ${dateLongue(art.debut)} au ${dateLongue(art.fin)}` : `Version en vigueur depuis le ${dateLongue(art.debut)}`}</span>` : ''}</div>
      ${art.chemin.length ? `<div class="ter petit">${esc(art.chemin.join(' › '))}</div>` : ''}
      <hr>
      <div class="article-texte">${(art.texte || 'Texte indisponible.').split('\n\n').map((p) => `<p>${esc(p)}</p>`).join('')}</div>
      ${art.nota ? `<h4>Nota</h4><div class="sec petit">${art.nota.split('\n\n').map((p) => `<p>${esc(p)}</p>`).join('')}</div>` : ''}
    </div>`;
}

async function lfRechercher() {
  const o = onglet(); const lf = o.lf;
  const q = lf.requete.trim(); if (!q) return;
  if (!LF.Identifiants.configure) { window.open(LF.urlRechercheSite(q), '_blank', 'noopener'); return; }
  lf.rubrique = 'recherche'; lf.enCours = true; lf.erreur = null; rendreTout();
  try {
    lf.resultats = await LF.rechercher(q, lf.portee);
    if (!lf.resultats.length) lf.erreur = `Aucun résultat pour « ${q} ».`;
  } catch (e) { lf.resultats = []; lf.erreur = e.message; }
  lf.enCours = false; if (onglet() === o) rendreTout();
}

async function lfOuvrirArticle(o, promesse) {
  o.lf.chargementArticle = true; if (onglet() === o) rendreLFDetail();
  try {
    const art = await promesse;
    o.lf.article = art; o.lf.choix = art.id;
    const hist = LS.get('lf.historique', []).filter((h) => h.id !== art.id);
    hist.unshift({ id: art.id, titre: art.titreTexte, num: art.num, section: art.chemin[art.chemin.length - 1] || '', extrait: '', estArticle: true });
    LS.set('lf.historique', hist.slice(0, 60));
  } catch (e) { o.lf.erreur = e.message; D.erreur = e.message; }
  o.lf.chargementArticle = false; sauverOnglets();
  if (onglet() === o) rendreTout();
}

async function lfChargerTable(o, nom) {
  o.lf.tables = o.lf.tables || {};
  if (o.lf.tables[nom]) return;
  o.lf.enCours = true; o.lf.erreur = null; rendreLFMilieu();
  try { o.lf.tables[nom] = await LF.tableDesMatieres(nom); } catch (e) { o.lf.erreur = e.message; }
  o.lf.enCours = false; if (onglet() === o) rendreLFMilieu();
}

function ouvrirLegifrance({ requete = '', ref = null, articleID = null } = {}) {
  const o = ouvrirOnglet('legifrance');
  o.lf.requete = requete;
  if (ref && ref.type === 'article') lfOuvrirArticle(o, LF.trouverArticle(ref.code, ref.numero));
  else if (ref && ref.type === 'loi') { o.lf.requete = `loi n° ${ref.numero}`; lfRechercher(); }
  else if (articleID) lfOuvrirArticle(o, LF.article(articleID));
  else if (requete) lfRechercher();
  setTimeout(() => $('#recherche').focus(), 0);
}

// ================================================================ export PDF

let exportEnCours = null;

/** Examens couverts par une rubrique (texte, lecture, partie ou examen), dans l'ordre de la procédure. */
function examensDe(rubrique) {
  const [type, val] = rubrique.split(':');
  const [dl, rg, pt] = (val || '').split('|');
  const tous = [...D.examens.values()];
  let choisis = [];
  if (type === 'examen') choisis = tous.filter((e) => e.uid === val);
  else if (type === 'dossier') choisis = tous.filter((e) => e.dossier === val);
  else if (type === 'lecture') choisis = tous.filter((e) => e.dossier === dl && String(e.rang) === rg);
  else if (type === 'partie') choisis = tous.filter((e) => e.dossier === dl && String(e.rang) === rg && e.partie === pt);
  return choisis.sort((x, y) => x.ordre - y.ordre || (x.partie > y.partie ? 1 : -1) || y.total - x.total).map((e) => e.uid);
}

function exporter(amdts, { examen = null, nom = 'liasse' } = {}) {
  const liste = amdts.filter((a) => String(a.uid).startsWith('AMA'));
  if (!liste.length) return;
  if (liste.length === 1 && !examen) { window.open(`https://www.assemblee-nationale.fr/dyn/opendata/${liste[0].uid}.pdf`, '_blank', 'noopener'); return; }
  const jetonGH = LS.get('github.jeton', '');
  if (!jetonGH) {
    exportEnCours = { fini: true, html: "Pour assembler plusieurs amendements en un PDF, ajoutez un jeton GitHub dans Réglages › Dépôt (le PDF est fabriqué sur GitHub)." };
    rendreBandeaux(); return;
  }
  const uids = examen ? '' : liste.map((a) => a.uid).join(',');
  if (uids.length > 60000) {
    exportEnCours = { fini: true, html: "Sélection trop grande pour un seul envoi : exportez plutôt la liasse d'un examen (clic droit sur l'examen dans la barre latérale)." };
    rendreBandeaux(); return;
  }
  if (liste.length > 300 && !confirm(`Assembler ${liste.length} amendements en un PDF ? Comptez quelques minutes.`)) return;
  const d = new Date();
  const horodatage = `${d.getFullYear()}${String(d.getMonth() + 1).padStart(2, '0')}${String(d.getDate()).padStart(2, '0')}-${String(d.getHours()).padStart(2, '0')}${String(d.getMinutes()).padStart(2, '0')}${String(d.getSeconds()).padStart(2, '0')}`;
  const fichier = `${nom.normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/[^A-Za-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 80)}-${horodatage}.pdf`;
  lancerLiasse({ examen: examen || '', uids, fichier, nombre: liste.length });
}

async function api(chemin, options = {}) {
  const rep = await fetch(`https://api.github.com/repos/${R.depot}/${chemin}`, {
    ...options,
    headers: { Authorization: `Bearer ${LS.get('github.jeton', '')}`, Accept: 'application/vnd.github+json', 'X-GitHub-Api-Version': '2022-11-28', ...(options.body ? { 'Content-Type': 'application/json' } : {}) },
  });
  if (!rep.ok) { const m = (await rep.json().catch(() => ({}))).message; throw new Error(`GitHub a répondu ${rep.status}${m ? ' : ' + m : ''}`); }
  return rep.status === 204 ? null : rep.json();
}

async function lancerLiasse({ examen, uids, fichier, nombre }) {
  const depart = Date.now() - 5000;
  exportEnCours = { fini: false, html: `Préparation du PDF (${pluriel(nombre, 'amendement')}) sur GitHub…` };
  rendreBandeaux();
  try {
    await api('actions/workflows/liasse.yml/dispatches', { method: 'POST', body: JSON.stringify({ ref: R.branche, inputs: { examen, uids, fichier } }) });
    let run = null;
    for (let i = 0; i < 360; i++) {
      await new Promise((r) => setTimeout(r, i < 6 ? 5000 : 10000));
      const runs = await api('actions/workflows/liasse.yml/runs?per_page=10&event=workflow_dispatch');
      run = (runs.workflow_runs || []).filter((x) => Date.parse(x.created_at) >= depart).pop() || run;
      if (!run) continue;
      if (run.status === 'completed') break;
      exportEnCours.html = `PDF en cours d'assemblage sur GitHub (${pluriel(nombre, 'amendement')})… <a href="${run.html_url}" target="_blank" rel="noopener">suivre</a>`;
      rendreBandeaux();
    }
    if (run && run.conclusion === 'success') {
      const url = `https://github.com/${R.depot}/releases/download/liasses/${fichier}`;
      exportEnCours = { fini: true, html: `PDF prêt : <a href="${url}" target="_blank" rel="noopener">télécharger ${esc(fichier)}</a>` };
      try { window.open(url, '_blank', 'noopener'); } catch { /* fenêtre bloquée : le lien reste affiché */ }
    } else {
      exportEnCours = { fini: true, html: `L'assemblage du PDF a échoué. ${run ? `<a href="${run.html_url}" target="_blank" rel="noopener">Voir le détail sur GitHub</a>` : ''}` };
    }
  } catch (e) {
    exportEnCours = { fini: true, html: esc(`Export impossible : ${e.message}`) };
  }
  rendreBandeaux();
}

// ================================================================ menus contextuels

function menu(x, y, items) {
  fermerMenu();
  const m = document.createElement('div');
  m.className = 'menu'; m.id = 'menu';
  m.innerHTML = items.map((it, i) => it === '-' ? '<hr>' : `<button data-i="${i}" ${it.inactif ? 'disabled' : ''}>${esc(it.titre)}</button>`).join('');
  document.body.appendChild(m);
  m.style.left = `${Math.min(x, innerWidth - m.offsetWidth - 8)}px`;
  m.style.top = `${Math.min(y, innerHeight - m.offsetHeight - 8)}px`;
  m.addEventListener('click', (e) => {
    const b = e.target.closest('button[data-i]'); if (!b) return;
    fermerMenu(); items[Number(b.dataset.i)].action();
  });
}
function fermerMenu() { const m = $('#menu'); if (m) m.remove(); }

function menuExport(x, y) {
  const o = onglet();
  const sel = o.sel.map((u) => D.amdts.get(u)).filter(Boolean);
  const [type] = o.rubrique.split(':');
  menu(x, y, [
    { titre: sel.length > 1 ? `Sélection (${sel.length})` : 'Amendement sélectionné', inactif: !sel.length, action: () => exporter(sel, { nom: `selection-${titreRubrique(o.rubrique)}` }) },
    { titre: `Toute la liste, en liasse (${courante.length.toLocaleString('fr-FR')})`, inactif: !courante.length,
      action: () => (['examen', 'dossier', 'lecture', 'partie'].includes(type) && !o.recherche)
        ? exporter(courante, { examen: examensDe(o.rubrique).join(','), nom: `liasse-${titreRubrique(o.rubrique)}` })
        : exporter(ordreLiasse(courante), { nom: `liasse-${titreRubrique(o.rubrique)}` }) },
  ]);
}

// ================================================================ réglages

function ouvrirReglages() {
  const fond = document.createElement('div');
  fond.className = 'voile'; fond.id = 'voile';
  fond.innerHTML = `<div class="feuille" role="dialog" aria-label="Réglages">
    <div class="feuille-entete"><h2>Réglages</h2><button class="outil" data-action="fermer-reglages" aria-label="Fermer">${icone(I.fermer, 16)}</button></div>
    <div class="feuille-corps">
      <section><h3>Dépôt GitHub</h3>
        <label>Dépôt <input id="r-depot" class="champ" value="${esc(R.depot)}" placeholder="compte/veille-amendements"></label>
        <label>Jeton GitHub (facultatif) <input id="r-jeton" class="champ" type="password" value="${esc(LS.get('github.jeton', ''))}" placeholder="github_pat_…"></label>
        <p class="aide">Le jeton permet de lancer une collecte à la demande, d'assembler des liasses PDF et de modifier les textes suivis. Il reste dans ce navigateur.</p>
        <div class="boutons"><button class="bouton secondaire" data-action="lancer-collecte">Lancer une collecte maintenant</button></div>
      </section>
      <section><h3>Légifrance (API PISTE)</h3>
        <label>Client ID <input id="r-pid" class="champ" value="${esc(LF.Identifiants.id)}"></label>
        <label>Client Secret <input id="r-psecret" class="champ" type="password" value="${esc(LF.Identifiants.secret)}"></label>
        <p class="aide">Gratuit : sur piste.gouv.fr, créez un compte, acceptez les CGU de l'API Légifrance, cochez l'API Légifrance dans votre application et copiez ses identifiants. Ils restent dans ce navigateur.</p>
        <div class="boutons"><button class="bouton secondaire" data-action="tester-lf">Tester la connexion</button><span id="r-lf-message" class="aide"></span></div>
      </section>
      <section><h3>Notifications</h3>
        <label class="case"><input id="r-notif" type="checkbox" ${LS.get('notifications', false) ? 'checked' : ''}> Notifier les nouveaux changements quand l'app est ouverte</label>
      </section>
      <section><h3>Textes suivis</h3><div id="r-config"><p class="aide">Chargement…</p></div></section>
    </div>
    <div class="feuille-pied"><span id="r-message" class="aide"></span><button class="bouton" data-action="enregistrer-reglages">Enregistrer</button></div>
  </div>`;
  document.body.appendChild(fond);
  chargerConfig();
}

let configDepot = null; let disponibles = [];
async function chargerConfig() {
  const zone = $('#r-config'); if (!zone) return;
  try {
    configDepot = await lireJSON('config.json');
    disponibles = await lireJSON('data/dossiers_disponibles.json').catch(() => []);
    rendreConfig();
  } catch (e) { zone.innerHTML = `<p class="aide">${esc(e.message)}</p>`; }
}
function rendreConfig() {
  const zone = $('#r-config'); if (!zone || !configDepot) return;
  zone.innerHTML = `
    ${configDepot.dossiers.map((d, i) => `<div class="ligne-config"><input class="champ" data-dossier="${i}" value="${esc(d.nom)}"><code>${esc(d.uid)}</code><button class="outil" data-action="retirer-dossier" data-i="${i}" aria-label="Retirer">${icone(I.fermer, 13)}</button></div>`).join('')}
    <label>Ajouter un texte <input id="r-ajout" class="champ" placeholder="Rechercher un dossier législatif (ex. « finances pour 2028 »)"></label>
    <div id="r-propositions"></div>
    <p class="aide">Enregistrer cette liste nécessite le jeton GitHub ; elle s'applique à la collecte suivante. Vous pouvez aussi suivre un texte depuis « Textes en cours ».</p>`;
}

async function enregistrerReglages() {
  const msg = $('#r-message');
  const depot = $('#r-depot').value.trim();
  if (depot && depot !== depotParDefaut()) LS.set('depot', depot); else LS.set('depot', '');
  LS.set('github.jeton', $('#r-jeton').value.trim());
  LF.Identifiants.enregistrer($('#r-pid').value, $('#r-psecret').value);
  const notif = $('#r-notif').checked;
  LS.set('notifications', notif);
  if (notif && 'Notification' in window && Notification.permission === 'default') Notification.requestPermission();
  if (configDepot && LS.get('github.jeton', '')) {
    document.querySelectorAll('[data-dossier]').forEach((el) => { configDepot.dossiers[Number(el.dataset.dossier)].nom = el.value.trim(); });
    try {
      msg.textContent = 'Enregistrement sur GitHub…';
      const actuel = await api(`contents/config.json?ref=${R.branche}`);
      const contenu = JSON.stringify(configDepot, null, 2) + '\n';
      await api('contents/config.json', { method: 'PUT', body: JSON.stringify({ message: "Réglages : textes suivis (depuis l'app web)", content: btoa(unescape(encodeURIComponent(contenu))), sha: actuel.sha, branch: R.branche }) });
      msg.textContent = 'Enregistré. La prochaine collecte en tiendra compte.';
    } catch (e) { msg.textContent = e.message; return; }
  } else {
    msg.textContent = 'Enregistré dans ce navigateur.';
  }
  setTimeout(() => { $('#voile')?.remove(); actualiser(); }, 700);
}

// ================================================================ notifications

function notifier(evts, anciens) {
  const ref = LS.get('dernierNotifie', Date.now());
  const nouveaux = evts.filter((e) => Date.parse(e.ts) > ref && !anciens.has(e.id));
  const plusRecent = Math.max(ref, ...evts.map((e) => Date.parse(e.ts)));
  LS.set('dernierNotifie', plusRecent);
  if (!nouveaux.length || !LS.get('notifications', false) || !('Notification' in window) || Notification.permission !== 'granted') return;
  if (nouveaux.length <= 3) {
    for (const e of nouveaux) new Notification(`${e.dossier_nom} · ${e.organe}`, { body: `${e.type === 'nouveau' ? 'Nouvel amendement' : e.apres} n° ${e.num} — ${e.aut} — ${e.art}`, tag: e.id });
  } else {
    new Notification(`${nouveaux.length} changements sur les amendements`, { body: 'Ouvrez Veille amendements pour les voir.' });
  }
}

// ================================================================ événements

function choisir(o, uid, i, e) {
  if (e.metaKey || e.ctrlKey) {
    o.sel = o.sel.includes(uid) ? o.sel.filter((u) => u !== uid) : [...o.sel, uid];
    o.ancre = i;
  } else if (e.shiftKey && o.ancre !== null) {
    const [a, b] = [Math.min(o.ancre, i), Math.max(o.ancre, i)];
    o.sel = courante.slice(a, b + 1).map((x) => x.uid);
  } else {
    o.sel = [uid]; o.ancre = i;
  }
  if (o.sel.length === 1) marquerLu(uid);
  rendreLignes(); rendreDetail(); rendreLaterale();
  const sous = $('#milieu small'); const n = baseOnglet(o).length;
  if (sous) sous.textContent = `${pluriel(courante.length, 'amendement')}${courante.length !== n ? ` sur ${n.toLocaleString('fr-FR')}` : ''}${o.sel.length > 1 ? ` · ${o.sel.length} sélectionnés` : ''}`;
}

document.addEventListener('click', (e) => {
  if (!e.target.closest('#menu')) fermerMenu();
  if (pop && !e.target.closest('#pop') && !e.target.closest('[data-action="col-menu"]')) fermerPop();
  if (!e.target.closest('#bulle') && !e.target.closest('[data-action="ref"]')) fermerBulle();
  const el = e.target.closest('[data-action]'); if (!el) return;
  const o = onglet(); const act = el.dataset.action;
  switch (act) {
    case 'onglet': if (!e.target.closest('.fermer')) { actif = el.dataset.id; sauverOnglets(); rendreTout(); } break;
    case 'fermer-onglet': e.stopPropagation(); fermerOnglet(el.dataset.id); break;
    case 'menu-onglet': { const r = el.getBoundingClientRect(); menu(r.left, r.bottom + 4, [
      { titre: 'Nouvel onglet Amendements', action: () => ouvrirOnglet('amendements') },
      { titre: 'Nouvel onglet Légifrance', action: () => ouvrirLegifrance() }]); break; }
    case 'encours': o.rubrique = 'encours'; o.recherche = ''; o.sel = []; sauverOnglets(); rendreTout(); break;
    case 'texte': if (!e.target.closest('.etoile')) ouvrirTexte(el.dataset.uid); break;
    case 'texte-suivre': { e.stopPropagation(); const t = textesCourants.find((x) => x.uid === el.dataset.uid); if (t) confirmerSuivi(t, !t.suivi); break; }
    case 'confirmer-suivi': el.disabled = true; modifierSuivi(el.dataset.uid, el.dataset.ajout === '1'); break;
    case 'trier-textes': { const c = el.dataset.valeur; const st = o.textes; st.tri = { col: c, asc: st.tri.col === c ? !st.tri.asc : ['titre', 'nature'].includes(c) }; sauverOnglets(); rendreTextesEnCours(); break; }
    case 'textes-suivis': o.textes.suivis = !o.textes.suivis; sauverOnglets(); rendreTextesEnCours(); break;
    case 'filtres-reinit': o.filtres = filtresVides(); fermerPop(); changerFiltres(o); break;
    case 'col-menu': if (pop && pop.col === el.dataset.col) fermerPop(); else ouvrirPop(el.dataset.col, el); break;
    case 'pop-tri': o.tri = { col: pop.col, asc: el.dataset.sens === '1' }; sauverOnglets(); rendreMilieu(); break;
    case 'pop-marque': o.filtres.marque = o.filtres.marque === el.dataset.valeur ? '' : el.dataset.valeur; changerFiltres(o); break;
    case 'pop-depot': o.filtres.depot = o.filtres.depot === el.dataset.valeur ? '' : el.dataset.valeur; changerFiltres(o); break;
    case 'pop-val': { const lst = o.filtres[pop.col]; const v = el.dataset.valeur; o.filtres[pop.col] = lst.includes(v) ? lst.filter((x) => x !== v) : [...lst, v]; changerFiltres(o); break; }
    case 'pop-effacer': { const c = pop.col; if (LISTES.includes(c)) o.filtres[c] = []; if (c === 'ddep') o.filtres.depot = ''; if (c === 'marques') o.filtres.marque = ''; changerFiltres(o); break; }
    case 'pop-cosig': {
      const cosig = el.dataset.valeur === '1'; if (cosig === o.filtres.cosig) break;
      o.filtres.cosig = cosig; o.filtres.aut = [];
      if (cosig) chargerSignataires().then(() => { if (onglet() === o) rendreMilieu(); });
      changerFiltres(o); break;
    }
    case 'replier': replis[el.dataset.cle] = el.getAttribute('aria-label') === 'Replier'; LS.set('replis', replis); rendreLaterale(); break;
    case 'rubrique': fermerPop(); if (o.rubrique !== el.dataset.valeur) o.filtres = filtresVides(); o.rubrique = el.dataset.valeur; o.sel = []; o.defil = 0; sauverOnglets(); rendreTout(); break;
    case 'choisir': choisir(o, el.dataset.uid, Number(el.dataset.i), e); break;
    case 'trier': { const c = el.dataset.valeur; o.tri = { col: c, asc: o.tri.col === c ? !o.tri.asc : true }; sauverOnglets(); rendreMilieu(); break; }
    case 'tout-lu': marquerLu(courante.map((a) => a.uid)); rendreTout(); break;
    case 'suivre': basculerSuivi(o.sel); rendreLignes(); rendreDetail(); rendreLaterale(); break;
    case 'basculer-lu': marquerLu(o.sel, !estNonLu(o.sel[0])); rendreLignes(); rendreDetail(); rendreLaterale(); break;
    case 'actualiser': actualiser(); break;
    case 'reglages': $('#voile')?.remove(); ouvrirReglages(); break;
    case 'fermer-reglages': $('#voile')?.remove(); break;
    case 'enregistrer-reglages': enregistrerReglages(); break;
    case 'fermer-erreur': D.erreur = null; rendreBandeaux(); break;
    case 'fermer-export': exportEnCours = null; rendreBandeaux(); break;
    case 'menu-export': { const r = el.getBoundingClientRect(); menuExport(r.left - 180, r.bottom + 4); break; }
    case 'export-selection': exporter(o.sel.map((u) => D.amdts.get(u)).filter(Boolean), { nom: `selection-${titreRubrique(o.rubrique)}` }); break;
    case 'legifrance': ouvrirLegifrance({ requete: o.type === 'amendements' ? '' : '' }); break;
    case 'aller': allerA(el.dataset.uid); break;
    case 'ref': e.preventDefault(); afficherReference(JSON.parse(el.dataset.ref), el); break;
    case 'ref-onglet': { const b = $('#bulle'); const r = JSON.parse(b.dataset.ref); fermerBulle(); ouvrirLegifrance(b.dataset.article ? { articleID: b.dataset.article } : { ref: r }); break; }
    case 'lf-rubrique': o.lf.rubrique = el.dataset.valeur; o.lf.erreur = null; sauverOnglets(); rendreTout(); if (o.lf.rubrique.startsWith('code:')) lfChargerTable(o, o.lf.rubrique.slice(5)); break;
    case 'lf-choisir':
      if (el.dataset.article === '1') { o.lf.choix = el.dataset.id; lfOuvrirArticle(o, LF.article(el.dataset.id)); rendreLFMilieu(); }
      else window.open(LF.urlTexteSite(el.dataset.id), '_blank', 'noopener');
      break;
    case 'lf-deplier': { const id = el.dataset.id; o.lf.ouverts = o.lf.ouverts.includes(id) ? o.lf.ouverts.filter((x) => x !== id) : [...o.lf.ouverts, id]; rendreLFMilieu(); break; }
    case 'lf-favori': {
      const art = o.lf.article; let fav = LS.get('lf.favoris', []);
      fav = fav.some((f) => f.id === art.id) ? fav.filter((f) => f.id !== art.id) : [{ id: art.id, titre: art.titreTexte, num: art.num, section: art.chemin[art.chemin.length - 1] || '', extrait: '', estArticle: true }, ...fav];
      LS.set('lf.favoris', fav); rendreLFDetail(); rendreLFLaterale(); break;
    }
    case 'lf-copier': { const art = o.lf.article; navigator.clipboard?.writeText(`Article ${art.num} — ${art.titreTexte}\n\n${art.texte}`); break; }
    case 'lancer-collecte': api('actions/workflows/collecte.yml/dispatches', { method: 'POST', body: JSON.stringify({ ref: R.branche }) })
      .then(() => { $('#r-message').textContent = 'Collecte lancée : nouvelles données dans 1 à 3 minutes.'; })
      .catch((err) => { $('#r-message').textContent = err.message; }); break;
    case 'tester-lf': {
      LF.Identifiants.enregistrer($('#r-pid').value, $('#r-psecret').value);
      const m = $('#r-lf-message'); m.textContent = 'Test…';
      LF.testerConnexion().then(() => { m.textContent = 'Connexion réussie.'; }).catch((err) => { m.textContent = err.message; });
      break;
    }
    case 'retirer-dossier': configDepot.dossiers.splice(Number(el.dataset.i), 1); rendreConfig(); break;
    case 'ajouter-dossier': {
      const d = disponibles.find((x) => x.uid === el.dataset.uid);
      if (d && !configDepot.dossiers.some((x) => x.uid === d.uid)) {
        const nom = d.libelle.split(' (Textes')[0].replace('Projet de loi de financement de la sécurité sociale pour', 'PLFSS').replace('Projet de loi de finances rectificative pour', 'PLFR').replace('Projet de loi de finances pour', 'PLF');
        configDepot.dossiers.push({ uid: d.uid, nom });
      }
      rendreConfig(); break;
    }
    default: break;
  }
});

document.addEventListener('contextmenu', (e) => {
  const lig = e.target.closest('[data-action="choisir"]');
  const rub = e.target.closest('[data-menu="liasse"]');
  const txt = e.target.closest('[data-action="texte"]');
  const o = onglet();
  if (txt) {
    e.preventDefault();
    const t = textesCourants.find((x) => x.uid === txt.dataset.uid); if (!t) return;
    menu(e.clientX, e.clientY, [
      { titre: 'Voir les amendements', inactif: !t.suivi, action: () => ouvrirTexte(t.uid) },
      { titre: t.suivi ? 'Ne plus suivre ce texte' : 'Suivre ce texte', action: () => confirmerSuivi(t, !t.suivi) },
      '-',
      { titre: "Ouvrir le dossier sur le site de l'Assemblée", action: () => window.open(`https://www.assemblee-nationale.fr/dyn/17/dossiers/${t.uid}`, '_blank', 'noopener') },
    ]);
  } else if (rub) {
    e.preventDefault();
    const liste = selectionRubrique(rub.dataset.valeur);
    menu(e.clientX, e.clientY, [{ titre: `Exporter la liasse en PDF (${liste.length.toLocaleString('fr-FR')})`,
      action: () => exporter(liste, { examen: examensDe(rub.dataset.valeur).join(','), nom: `liasse-${titreRubrique(rub.dataset.valeur)}` }) }]);
  } else if (lig && o.type === 'amendements') {
    e.preventDefault();
    if (!o.sel.includes(lig.dataset.uid)) choisir(o, lig.dataset.uid, Number(lig.dataset.i), {});
    const sel = o.sel.map((u) => D.amdts.get(u)).filter(Boolean);
    menu(e.clientX, e.clientY, [
      { titre: sel.length > 1 ? `Exporter en PDF (${sel.length})` : 'Ouvrir le PDF officiel', action: () => exporter(sel, { nom: `selection-${titreRubrique(o.rubrique)}` }) },
      '-',
      { titre: 'Marquer comme lu', action: () => { marquerLu(o.sel); rendreTout(); } },
      { titre: 'Marquer comme non lu', action: () => { marquerLu(o.sel, false); rendreTout(); } },
      { titre: 'Suivre / ne plus suivre', action: () => { basculerSuivi(o.sel); rendreTout(); } },
      '-',
      { titre: "Ouvrir sur le site de l'Assemblée", inactif: sel.length !== 1, action: () => window.open(sel[0].url, '_blank', 'noopener') },
    ]);
  }
});

document.addEventListener('input', (e) => {
  const o = onglet();
  if (e.target.id === 'recherche') {
    if (o.type === 'legifrance') o.lf.requete = e.target.value;
    else { o.recherche = e.target.value; o.defil = 0; if (o.rubrique === 'encours') rendreTextesEnCours(); else rendreMilieu(); }
  } else if (e.target.id === 'pop-q' && pop) {
    pop.q = e.target.value; rendrePop();
  } else if (e.target.id === 'filtre-codes') {
    o.lf.filtreCodes = e.target.value; const pos = e.target.selectionStart;
    rendreLFLaterale(); const c = $('#filtre-codes'); c.focus(); c.setSelectionRange(pos, pos);
  } else if (e.target.id === 'r-ajout') {
    const q = e.target.value.trim().toLowerCase();
    $('#r-propositions').innerHTML = q.length < 2 ? '' : disponibles.filter((d) => d.libelle.toLowerCase().includes(q)).slice(0, 6)
      .map((d) => `<button class="proposition" data-action="ajouter-dossier" data-uid="${esc(d.uid)}">${esc(d.libelle)}</button>`).join('');
  }
});

document.addEventListener('change', (e) => {
  const o = onglet();
  if (e.target.id === 'portee') { o.lf.portee = e.target.value; sauverOnglets(); if (o.lf.requete) lfRechercher(); }
  if (e.target.dataset.action === 'lf-version') lfOuvrirArticle(o, LF.article(e.target.value));
  if (e.target.dataset.filtreTextes) { o.textes[e.target.dataset.filtreTextes] = e.target.value; sauverOnglets(); rendreTextesEnCours(); }
});

document.addEventListener('keydown', (e) => {
  const o = onglet();
  if (e.target.id === 'recherche' && e.key === 'Enter' && o.type === 'legifrance') { lfRechercher(); return; }
  if (e.key === 'Escape') { fermerMenu(); fermerBulle(); fermerPop(); $('#voile')?.remove(); }
  const mod = e.altKey || ((e.metaKey || e.ctrlKey) && window.matchMedia('(display-mode: standalone)').matches);
  if (mod && e.code === 'KeyT') { e.preventDefault(); ouvrirOnglet('amendements'); return; }
  if (mod && e.code === 'KeyL') { e.preventDefault(); ouvrirLegifrance(); return; }
  if (mod && e.code === 'KeyW' && onglets.length > 1) { e.preventDefault(); fermerOnglet(actif); return; }
  if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'f') { e.preventDefault(); $('#recherche').focus(); return; }
  if (o.type === 'amendements' && o.rubrique !== 'encours' && ['ArrowDown', 'ArrowUp'].includes(e.key) && !/INPUT|SELECT|TEXTAREA/.test(document.activeElement.tagName)) {
    e.preventDefault();
    const i = Math.max(0, courante.findIndex((a) => a.uid === o.sel[o.sel.length - 1]));
    const j = Math.min(courante.length - 1, Math.max(0, i + (e.key === 'ArrowDown' ? 1 : -1) * (o.sel.length ? 1 : 0)));
    if (!courante[j]) return;
    choisir(o, courante[j].uid, j, {});
    const defil = $('#defil'); const h = HAUTEUR;
    if (j * h < defil.scrollTop) defil.scrollTop = j * h;
    else if ((j + 1) * h > defil.scrollTop + defil.clientHeight) defil.scrollTop = (j + 1) * h - defil.clientHeight;
  }
});

window.addEventListener('resize', () => { fermerPop(); rendreLignes(); });

// ================================================================ démarrage

rendreTout();
actualiser();
setInterval(actualiser, 5 * 60 * 1000);
document.addEventListener('visibilitychange', () => { if (!document.hidden && D.majLocale && Date.now() - D.majLocale > 120000) actualiser(); });
// Onglets Légifrance restaurés : recharger l'article affiché
for (const o of onglets) if (o.type === 'legifrance' && o.lf.articleID && LF.Identifiants.configure) lfOuvrirArticle(o, LF.article(o.lf.articleID));
