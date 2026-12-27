#!/usr/bin/env node
// Step 2 of the place-data pipeline: turn cached raw OpenStreetMap data into the static
// per-city JSON the app ships with, plus an index and a coverage report.
//
//   node pipeline/build.mjs            build every cached city
//   node pipeline/build.mjs madrid     build one city
//   node pipeline/build.mjs --partial  also build cities whose download is still in progress,
//                                      from the pieces fetched so far (marked partial in the index)
//
// What it does, per city:
//   1. classify named places into the app's categories and kinds
//   2. drop disused venues and duplicates (the same venue as a point and a building)
//   3. score popularity from how well documented a place is, minus a penalty for chains
//   4. match the hand-curated "well known" names (pipeline/curated/<id>.json)
//   5. keep the best places per category by popularity (never by distance), with
//      generous nightlife quotas, and always keep curated matches and student favourites
//   6. derive 20–40 neighbourhoods from OSM place nodes and the busiest nightlife areas
//   7. estimate price level and spend per head, scaled by the city's cost multiplier
//   8. parse OSM opening_hours into weekly intervals where the syntax is simple enough
//   9. tag the student favourites (curated/<id>.json "favourites") and add the ones the map is missing
//  10. keep the best documented hostels, guesthouses and hotels per trip style in "stays" (for the trip planner)
//
// Output: PlaceData/<id>.json, PlaceData/index.json, pipeline/reports/coverage.md,
//         pipeline/reports/unmatched.json
// Data © OpenStreetMap contributors, ODbL.

import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { CITIES, FX_PER_EUR, FX_DATE } from './cities.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.join(HERE, '..');
const CACHE = path.join(HERE, 'cache');
const CURATED = path.join(HERE, 'curated');
const OUT = path.join(ROOT, 'PlaceData');
const REPORTS = path.join(HERE, 'reports');

const CATS = ['coffee', 'food', 'sweet', 'bars', 'clubs', 'culture', 'outdoors', 'shops'];
const QUOTA = {
  big: { coffee: 280, food: 650, sweet: 120, bars: 450, clubs: 220, culture: 180, outdoors: 160, shops: 160 },
  mid: { coffee: 160, food: 380, sweet: 80, bars: 280, clubs: 130, culture: 110, outdoors: 110, shops: 100 },
  small: { coffee: 90, food: 220, sweet: 50, bars: 170, clubs: 70, culture: 60, outdoors: 80, shops: 60 },
};
// Places to sleep kept per city for each trip style (shoestring, comfortable, treat), best documented first.
const STAY_QUOTA = { big: 30, mid: 20, small: 12 };

// OpenStreetMap also uses "hostel" for shelters, care homes and student halls: nowhere to book for a weekend.
const NOT_BOOKABLE = /\b(homeless|shelter|refuge|church army|salvation army|caritas|emma[uü]s|hostel for (wo)?men|women's hostel|para menores|foyer|student(en)?(s|wohn\S*)? (residence|house|hall)|studentenwohnheim|residencia (universitaria|de estudiantes)|students house|student (living|housing|republic)|canvas student)\b/i;

// A place to sleep: its kind and the trip style it suits (0 shoestring, 1 comfortable, 2 treat), or null.
export function stayKind(t) {
  if (t.social_facility || /^(social_facility|student_accommodation)$/.test(t.amenity || '') || t.access === 'private') return null;
  if (NOT_BOOKABLE.test(`${t.name || ''} ${t['name:en'] || ''} ${t.description || ''}`)) return null;
  const stars = parseFloat(String(t.stars || '').replace(',', '.'));
  switch (t.tourism) {
    case 'hostel': return { k: 'hostel', s: 0 };
    case 'guest_house': return { k: 'guesthouse', s: 1 };
    case 'apartment': return { k: 'apartment', s: 1 };
    case 'motel': return { k: 'motel', s: 1 };
    case 'hotel':
      if (/hostel/i.test(t.name || '')) return { k: 'hostel', s: 0 };
      // a hotel with no stars mapped is usually mid-to-upper range, so it's offered as a treat
      return { k: 'hotel', s: !(stars > 0) || stars >= 4 ? 2 : 1, ...(stars > 0 ? { st: Math.min(5, Math.round(stars)) } : {}) };
    default: return null;
  }
}

// Estimated spend per head in euros at Madrid prices, by category and price level 0–4.
const SPEND = {
  coffee: [0, 3, 6, 10, 16],
  sweet: [0, 4, 7, 12, 18],
  food: [0, 12, 22, 40, 85],
  bars: [0, 8, 14, 24, 45],
  clubs: [0, 10, 16, 25, 45],
  culture: [0, 6, 12, 25, 45],
  outdoors: [0, 5, 12, 20, 40],
  shops: [0, 10, 20, 35, 60],
};

// ── helpers ────────────────────────────────────────────────────────────────

const R = 6371000;
function dist(aLat, aLon, bLat, bLon) {
  const toRad = Math.PI / 180;
  const dLat = (bLat - aLat) * toRad, dLon = (bLon - aLon) * toRad;
  const s = Math.sin(dLat / 2) ** 2 + Math.cos(aLat * toRad) * Math.cos(bLat * toRad) * Math.sin(dLon / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(s));
}

function stripAccents(s) {
  return s.normalize('NFD').replace(/[̀-ͯ]/g, '')
    .replace(/ß/g, 'ss').replace(/ø/g, 'o').replace(/Ø/g, 'O').replace(/æ/g, 'ae').replace(/Æ/g, 'AE')
    .replace(/ł/g, 'l').replace(/Ł/g, 'L').replace(/đ/g, 'd').replace(/Đ/g, 'D').replace(/ı/g, 'i')
    .replace(/œ/g, 'oe').replace(/þ/g, 'th').replace(/ð/g, 'd');
}

const FILLER = new Set(('bar bars club sala the discoteca disco discotheque nightclub restaurant restaurante ristorante ' +
  'cafe caffe cafeteria pub lounge cocktail cocktails taberna tavern trattoria osteria pizzeria brasserie bistro bistrot ' +
  'el la los las le les il lo gli i l de del di da du des der die das d and y e et at of on a an n').split(' '));

export function normalize(name) {
  if (!name) return '';
  // keep letters of every script (Greek, Cyrillic, Japanese...), not just a-z: names in local script must still match
  const base = stripAccents(String(name)).toLowerCase().replace(/&/g, ' and ').replace(/['’`´]/g, '').replace(/[^\p{L}\p{N}]+/gu, ' ');
  return base.split(' ').filter((w) => w && !FILLER.has(w)).join(' ');
}

// ── names people can read ──────────────────────────────────────────────────
// A name in Greek (or another non-Latin script) is shown in Latin letters: the mapped English name
// if there is one, else a romanised form; the original goes in the place's "l" field for the card.

const NON_LATIN = /[\u0370-\u03ff\u1f00-\u1fff\u0400-\u04ff\u0590-\u06ff\u0750-\u077f\u0e00-\u0e7f\u2d30-\u2d7f\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af\ufb50-\ufdff\ufe70-\ufeff]/;
const GREEK_PAIRS = { ου: 'ou', αυ: 'av', ευ: 'ev', ηυ: 'iv', γγ: 'ng', γξ: 'nx', γχ: 'nch', θ: 'th', χ: 'ch', ψ: 'ps' };
const GREEK = { α: 'a', β: 'v', γ: 'g', δ: 'd', ε: 'e', ζ: 'z', η: 'i', ι: 'i', κ: 'k', λ: 'l', μ: 'm', ν: 'n', ξ: 'x', ο: 'o',
  π: 'p', ρ: 'r', σ: 's', ς: 's', τ: 't', υ: 'y', φ: 'f', ω: 'o' };

// Romanise Greek (ELOT 743, simplified): "Μαύρο Πρόβατο" → "Mavro Provato", "Γκάζι" → "Gkazi".
export function romanizeGreek(text) {
  return text.split(/(\s+)/).map((word) => {
    const bare = word.normalize('NFD').replace(/[\u0300-\u036f]/g, '');
    const lower = bare.toLowerCase();
    let out = '';
    for (let i = 0; i < lower.length; i++) {
      const two = lower.slice(i, i + 2);
      if (i === 0 && two === 'μπ') { out += 'b'; i++; continue; }
      if (i === 0 && two === 'ντ') { out += 'd'; i++; continue; }
      if (i === 0 && two === 'γκ') { out += 'g'; i++; continue; }
      if (GREEK_PAIRS[two]) { out += GREEK_PAIRS[two]; i++; continue; }
      const one = lower[i];
      out += GREEK_PAIRS[one] ?? GREEK[one] ?? one;
    }
    if (!/[\u0370-\u03ff]/.test(bare)) return word;
    const allCaps = bare.length > 1 && bare === bare.toUpperCase() && bare !== lower;
    if (allCaps) return out.toUpperCase();
    return bare[0] !== lower[0] ? out[0].toUpperCase() + out.slice(1) : out;
  }).join('');
}

const isLatin = (v) => v && !NON_LATIN.test(v) && /[A-Za-z\u00c0-\u024f]/.test(v);

export function readableName(tags) {
  const name = tags.name;
  if (!name || !NON_LATIN.test(name)) return name;
  const entries = Object.entries(tags);
  const latin = [tags['name:en'], ...entries.filter(([k]) => /^name:[a-z]{2,3}[-_](Latn|rm)/.test(k)).map(([, v]) => v)].find(isLatin);
  if (latin) return latin;
  if (/[\u0370-\u03ff\u1f00-\u1fff]/.test(name)) return romanizeGreek(name);
  // no English or romanised name: another language's Latin-script name ("\u65e5\u4ecf\u4f1a\u9928" \u2192 name:fr "Maison franco-japonaise")
  return entries.filter(([k]) => /^name:[a-z]{2,3}$/.test(k)).map(([, v]) => v).find(isLatin) ?? name;
}

// Readable by someone who knows only the Latin alphabet: "D\u00e9lices de Belleville - \u5feb\u6a02\u7cd5\u9905\u5e97" is, "\u540d\u66f2\u55ab\u8336\u30e9\u30a4\u30aa\u30f3" is not.
export const readable = (s) => !!s && (!NON_LATIN.test(s) || /[A-Za-z\u00c0-\u024f]/.test(s));

// A neighbourhood's name for the app: Tokyo's numbered blocks ("Shibuya 3", "Nishi-Shinjuku 7") are one area.
function areaName(tags, city = {}) {
  // Malta maps "Tas-Sliema" and "San Ġiljan"; visitors know them as Sliema and Saint Julian's
  const en = city.areaNamesEn && isLatin(tags['name:en']) ? tags['name:en'] : null;
  let n = (en ?? readableName(tags))?.trim().replace(/\s+\d+(?:-ch[o\u014d]me)?$/i, '').replace(/\s+Ward$/, '');
  // a rename to null drops a name that isn't a neighbourhood (Patong's "Bangkok Boyz Town" is one alley)
  if (n && city.areaRename && Object.hasOwn(city.areaRename, n)) n = city.areaRename[n];
  if (!n) return null;
  if (!readable(n) || /\p{L}\d/u.test(n)) return null; // "Towarowa22" is a venue mapped as a place
  // Thai "chumchon" are communities of a few streets, and a station or resort is not a neighbourhood
  if (/^Chumchon\s|\sCommu(nity|\.)$|^Station$|\bResort\b/i.test(n)) return null;
  return n;
}

// The whole name, filler words kept: "The Jazz Cafe" → "the jazz cafe". Used only for exact, unambiguous
// matches of names that normalize() reduces to something generic ("jazz", "royal", "360").
function fullName(name) {
  if (!name) return '';
  return stripAccents(String(name)).toLowerCase().replace(/&/g, ' and ').replace(/['’`´]/g, '').replace(/[^\p{L}\p{N}]+/gu, ' ').trim();
}

const GENERIC = new Set(('central plaza mercado market terraza terrazza terrace rooftop roof jazz sky beach playa plage spiaggia ' +
  'garden jardin giardino museo museum park parque parco kiosko kiosk social house home corner station studio loft sunset ' +
  'paradise sol luna mar sea ocean blue azul vino wine beer cerveza birra bier coffee espresso tapas pizza sushi ramen ' +
  'gelato gelateria bakery panaderia boulangerie club bar cafe pub restaurant 1 2 3 360 sur norte nord sud centro centre center ' +
  'city town old new grand royal palace palacio port porto harbour harbor marina bay').split(' '));

function late(intervals) {
  return !!intervals && intervals.some(([, , e]) => e >= 25 * 60);
}

function isDisused(t) {
  if (Object.keys(t).some((k) => /^(disused|abandoned|was|removed|demolished|razed|destroyed):/.test(k))) return true;
  if (/^(closed|off)$/i.test((t.opening_hours || '').trim())) return true;
  if (/\((closed|cerrado|chiuso|fermé|geschlossen)\)/i.test(t.name || '')) return true;
  if (/permanently closed/i.test(t.name || '')) return true;
  if (t.end_date && /^\d{4}/.test(t.end_date) && t.end_date.slice(0, 4) < '2026') return true;
  if (t.access === 'private' && (t.leisure === 'park' || t.leisure === 'garden')) return true;
  return false;
}

// ── opening hours ──────────────────────────────────────────────────────────

const DAYS = ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];
const TIME = String.raw`\d{1,2}:\d{2}`;
const SPAN = String.raw`${TIME}\s*-\s*${TIME}\+?|${TIME}\+`;
const SUBRULE = new RegExp(String.raw`^(?:([A-Za-z][A-Za-z,\- ]*?)\s+)?((?:${SPAN})(?:\s*,\s*(?:${SPAN}))*|off|closed)\s*(?:"[^"]*")?$`);

function toMin(s) { const [h, m] = s.split(':').map(Number); return h * 60 + m; }

function parseDays(spec) {
  const out = new Set();
  let onlyHolidays = true;
  for (const tok of spec.replace(/\s+/g, '').split(',')) {
    if (!tok) continue;
    if (tok === 'PH' || tok === 'SH') continue;
    onlyHolidays = false;
    const m = tok.match(/^(Mo|Tu|We|Th|Fr|Sa|Su)(?:-(Mo|Tu|We|Th|Fr|Sa|Su))?$/);
    if (!m) return null;
    const a = DAYS.indexOf(m[1]), b = m[2] ? DAYS.indexOf(m[2]) : a;
    for (let d = a; ; d = (d + 1) % 7) { out.add(d); if (d === b) break; }
  }
  return onlyHolidays ? 'holiday' : out;
}

export function parseHours(raw) {
  if (!raw) return null;
  const s = raw.trim();
  if (s === '24/7' || s === 'Mo-Su 00:00-24:00') return DAYS.map((_, d) => [d, 0, 1440]);
  if (/Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec|week|easter|sunrise|sunset|dawn|dusk|\[|\|\||open|unknown/i.test(s.replace(/"[^"]*"/g, ''))) return null;
  const week = Array.from({ length: 7 }, () => null);
  for (const rule of s.split(/\s*;\s*/).filter(Boolean)) {
    const subs = rule.split(/,\s*(?=(?:Mo|Tu|We|Th|Fr|Sa|Su|PH)\b)/);
    subs.forEach((sub, idx) => {
      if (week === null) return;
      const m = sub.trim().match(SUBRULE);
      if (!m) throw new Error('unparsed');
      let days = m[1] ? parseDays(m[1]) : new Set([0, 1, 2, 3, 4, 5, 6]);
      if (days === null) throw new Error('unparsed');
      if (days === 'holiday') return;
      const times = m[2];
      const intervals = [];
      if (!/^(off|closed)$/.test(times)) {
        for (const span of times.split(/\s*,\s*/)) {
          if (span.endsWith('+') && !span.includes('-')) { const a = toMin(span.slice(0, -1)); intervals.push([a, a + 300]); continue; }
          const [a, bRaw] = span.replace('+', '').split(/\s*-\s*/);
          const start = toMin(a);
          let end = toMin(bRaw);
          if (end <= start) end += 1440;
          if (start >= 1440 || end > 2880) throw new Error('unparsed');
          intervals.push([start, end]);
        }
      }
      for (const d of days) {
        if (idx === 0 || week[d] === null) week[d] = [...intervals];
        else week[d].push(...intervals);
      }
    });
  }
  if (week.every((w) => w === null)) return null;
  const out = [];
  week.forEach((w, d) => (w || []).forEach(([a, b]) => out.push([d, a, b])));
  return out;
}

function safeParseHours(raw) { try { return parseHours(raw); } catch { return null; } }

// ── classification ─────────────────────────────────────────────────────────

const CUISINE = {
  tapas: 'tapas', spanish: 'Spanish', italian: 'Italian', pizza: 'pizza', japanese: 'Japanese', sushi: 'sushi',
  ramen: 'ramen', chinese: 'Chinese', thai: 'Thai', indian: 'Indian', mexican: 'Mexican', vietnamese: 'Vietnamese',
  korean: 'Korean', burger: 'burgers', vegan: 'vegan', vegetarian: 'vegetarian', seafood: 'seafood', fish: 'seafood',
  mediterranean: 'Mediterranean', french: 'French', greek: 'Greek', lebanese: 'Lebanese', middle_eastern: 'Middle Eastern',
  turkish: 'Turkish', kebab: 'kebab', peruvian: 'Peruvian', american: 'American', regional: 'local', portuguese: 'Portuguese',
  german: 'German', steak_house: 'steakhouse', brunch: 'brunch', breakfast: 'breakfast', sandwich: 'sandwiches',
  bagel: 'bagels', falafel: 'falafel', noodle: 'noodles', dumpling: 'dumplings', izakaya: 'izakaya', tempura: 'Japanese',
  udon: 'udon', soba: 'soba', yakitori: 'yakitori', georgian: 'Georgian', polish: 'Polish', czech: 'Czech',
  hungarian: 'Hungarian', austrian: 'Austrian', moroccan: 'Moroccan', israeli: 'Israeli', african: 'African',
  ethiopian: 'Ethiopian', argentinian: 'Argentinian', asian: 'Asian', fusion: 'fusion', international: 'international',
  basque: 'Basque', catalan: 'Catalan', andalusian: 'Andalusian', galician: 'Galician', tuscan: 'Tuscan',
  sicilian: 'Sicilian', neapolitan: 'pizza', piadina: 'piadina', crepe: 'crêpes', chicken: 'chicken', bbq: 'barbecue',
  barbecue: 'barbecue', australian: 'Australian', british: 'British', irish: 'Irish', scottish: 'Scottish',
  fish_and_chips: 'fish & chips', pasta: 'pasta', dim_sum: 'dim sum', hot_pot: 'hot pot', taiwanese: 'Taiwanese',
  indonesian: 'Indonesian', balinese: 'Balinese', malaysian: 'Malaysian', icelandic: 'Icelandic', danish: 'Danish',
  swedish: 'Swedish', nordic: 'Nordic', scandinavian: 'Nordic', poke: 'poke', salad: 'salads', healthy: 'healthy',
  bakery: 'bakery', cafe: 'café', fine_dining: 'fine dining', gourmet: 'fine dining', wine_bar: 'wine bar',
  croatian: 'Croatian', albanian: 'Albanian', maltese: 'Maltese', venetian: 'Venetian', bolognese: 'Bolognese',
  emilian: 'Emilian', roman: 'Roman', ligurian: 'Ligurian', sardinian: 'Sardinian', provencal: 'Provençal', savoyard: 'Savoyard',
  swiss: 'Swiss', tyrolean: 'Tyrolean', bavarian: 'Bavarian', belgian: 'Belgian', dutch: 'Dutch', indonesian_dutch: 'Indonesian',
  south_african: 'South African', brazilian: 'Brazilian', caribbean: 'Caribbean', cuban: 'Cuban', colombian: 'Colombian',
  venezuelan: 'Venezuelan', arepa: 'arepas', empanada: 'empanadas', churros: 'churros', donut: 'doughnuts',
};

function cuisines(t) {
  return (t.cuisine || '').toLowerCase().split(/[;,]/).map((x) => x.trim()).filter(Boolean);
}

function classify(t) {
  const a = t.amenity, s = t.shop, tour = t.tourism, l = t.leisure;
  const name = (t.name || '').toLowerCase();
  const genre = ((t['music:genre'] || '') + ' ' + (t.genre || '') + ' ' + (t.music || '')).toLowerCase();
  const cu = cuisines(t);
  if (a === 'nightclub') {
    if (/techno|house|electro/.test(genre + ' ' + name)) return { cat: 'clubs', kind: 'techno club' };
    if (/jazz/.test(genre + ' ' + name)) return { cat: 'clubs', kind: 'jazz' };
    return { cat: 'clubs', kind: 'club' };
  }
  if (a === 'music_venue' || a === 'concert_hall' || (a === 'theatre' && t['theatre:type'] === 'concert_hall')) {
    return { cat: 'clubs', kind: /jazz/.test(genre + ' ' + name) ? 'jazz' : 'live music' };
  }
  if (a === 'bar' || a === 'pub' || a === 'biergarten') {
    if (t.rooftop === 'yes' || /rooftop|azotea|sky ?bar|\broof\b|terrazza panoramica/.test(name)) return { cat: 'bars', kind: 'rooftop' };
    if (/jazz/.test(genre + ' ' + name)) return { cat: 'clubs', kind: 'jazz' };
    if (a === 'biergarten' || t.beer_garden === 'yes' || /biergarten|beer garden/.test(name)) return { cat: 'bars', kind: 'beer garden' };
    if (t.cocktails === 'yes' || t['drink:cocktail'] === 'yes' || /cocktail|c[oó]ctel|speakeasy|mixolog/.test(name)) return { cat: 'bars', kind: 'cocktail bar' };
    if (/^(served|yes)$/.test(t['drink:wine'] || '') || /\bvino|\bvinos|wine|vinoteca|enoteca|bodega|\bcave\b|weinbar|vinho|vinbar|\bvin\b|winebar/.test(name)) return { cat: 'bars', kind: 'wine bar' };
    if (t.craft_beer === 'yes' || t.microbrewery === 'yes' || /craft|cervecer|birrific|brew|taproom|tap room|beer|bierh|ale ?house|pivovar|piwiarnia/.test(name)) return { cat: 'bars', kind: 'craft beer' };
    if (t.live_music === 'yes') return { cat: 'bars', kind: 'live music bar' };
    if (a === 'pub') return { cat: 'bars', kind: 'pub' };
    if (/karaoke/.test(name)) return { cat: 'bars', kind: 'karaoke' };
    return { cat: 'bars', kind: 'bar' };
  }
  if (a === 'ice_cream') return { cat: 'sweet', kind: 'ice cream' };
  if (a === 'cafe') {
    if (cu.some((c) => /ice_cream|frozen_yogurt|gelato/.test(c))) return { cat: 'sweet', kind: 'ice cream' };
    if (cu.some((c) => /cake|dessert|pastry|donut|crepe|churro|waffle|chocolate/.test(c)) || /churrer|pasteler|pâtisserie|patisserie|pasticceria|cukrár|cukier|konditor|chocolat/.test(name)) return { cat: 'sweet', kind: 'pastry & dessert' };
    if (cu.includes('brunch') || cu.includes('breakfast') || /brunch/.test(name)) return { cat: 'coffee', kind: 'brunch café' };
    if (cu.includes('bubble_tea') || /bubble tea/.test(name)) return { cat: 'sweet', kind: 'bubble tea' };
    if (cu.includes('tea') || /\btea\b|teahouse|salón de té|kissa/.test(name)) return { cat: 'coffee', kind: 'tea room' };
    return { cat: 'coffee', kind: cu.includes('coffee_shop') || /roaster|specialty|tostador/.test(name) ? 'specialty coffee' : 'café' };
  }
  if (a === 'restaurant' || a === 'fast_food' || a === 'food_court') {
    if (a === 'food_court') return { cat: 'food', kind: 'food hall' };
    if (cu.some((c) => /ice_cream|gelato/.test(c))) return { cat: 'sweet', kind: 'ice cream' };
    if (cu.includes('brunch') || /brunch/.test(name)) return { cat: 'food', kind: 'brunch' };
    for (const c of cu) if (CUISINE[c]) return { cat: 'food', kind: CUISINE[c] };
    if (/ramen/.test(name)) return { cat: 'food', kind: 'ramen' };
    if (/sushi/.test(name)) return { cat: 'food', kind: 'sushi' };
    if (/pizz/.test(name)) return { cat: 'food', kind: 'pizza' };
    if (/taquer|tacos/.test(name)) return { cat: 'food', kind: 'Mexican' };
    if (/izakaya/.test(name)) return { cat: 'food', kind: 'izakaya' };
    if (/tapas|taberna|tasca|mesón|meson/.test(name)) return { cat: 'food', kind: 'tapas' };
    return { cat: 'food', kind: a === 'fast_food' ? 'quick bite' : 'restaurant' };
  }
  if (a === 'marketplace') return { cat: 'shops', kind: 'market' };
  if (a === 'theatre') return { cat: 'culture', kind: 'theatre' };
  if (a === 'arts_centre') return { cat: 'culture', kind: 'arts centre' };
  if (a === 'cinema') return { cat: 'culture', kind: 'cinema' };
  if (tour === 'museum') return { cat: 'culture', kind: 'museum' };
  if (tour === 'gallery') return { cat: 'culture', kind: 'gallery' };
  if (tour === 'viewpoint') return { cat: 'outdoors', kind: 'viewpoint' };
  if (l === 'beach_resort') return { cat: 'bars', kind: 'beach club' };
  if (l === 'park') return { cat: 'outdoors', kind: 'park' };
  if (l === 'garden') return { cat: 'outdoors', kind: 'garden' };
  if (l === 'nature_reserve') return { cat: 'outdoors', kind: 'nature reserve' };
  if (t.natural === 'beach') return { cat: 'outdoors', kind: 'beach' };
  if (s === 'books') return { cat: 'shops', kind: 'bookshop' };
  if (s === 'second_hand' || s === 'clothes') return { cat: 'shops', kind: 'vintage' };
  if (s === 'antiques') return { cat: 'shops', kind: 'antiques' };
  if (s === 'music') return { cat: 'shops', kind: 'records' };
  if (s === 'wine') return { cat: 'shops', kind: 'wine shop' };
  if (s === 'chocolate') return { cat: 'sweet', kind: 'chocolate' };
  if (s === 'pastry' || s === 'confectionery') return { cat: 'sweet', kind: 'pastry & dessert' };
  if (s === 'bakery') return { cat: 'sweet', kind: 'bakery' };
  return null;
}

function priceLevel(cat, kind, t, curatedGroup) {
  const tagged = t['price_range'] || t['price:range'] || t['price_level'];
  if (tagged) {
    const n = (tagged.match(/[€$£¥]/g) || []).length;
    if (n >= 1 && n <= 4) return n;
  }
  let p;
  switch (cat) {
    case 'coffee': p = kind === 'brunch café' ? 2 : 1; break;
    case 'sweet': p = kind === 'chocolate' ? 2 : 1; break;
    case 'food':
      if (t.amenity === 'fast_food' || ['kebab', 'pizza', 'sandwiches', 'quick bite', 'falafel', 'bagels', 'piadina', 'empanadas', 'arepas', 'chicken', 'fish & chips', 'noodles', 'dumplings', 'food hall'].includes(kind)) p = 1;
      else if (['fine dining'].includes(kind) || t.stars || /michelin/i.test(t.description || '')) p = 4;
      else if (['sushi', 'steakhouse', 'seafood', 'French', 'fusion', 'Basque'].includes(kind)) p = 3;
      else p = 2;
      break;
    case 'bars':
      p = { 'cocktail bar': 3, rooftop: 3, 'beach club': 4, 'wine bar': 2, pub: 2, 'craft beer': 2, 'beer garden': 2, karaoke: 2 }[kind] ?? 2;
      break;
    case 'clubs': p = kind === 'club' || kind === 'techno club' ? 3 : 2; break;
    case 'culture':
      if (t.fee === 'no') p = 0;
      else if (kind === 'gallery') p = t.fee === 'yes' ? 1 : 0;
      else p = { theatre: 3, cinema: 2, museum: 2, 'arts centre': 1 }[kind] ?? 2;
      break;
    case 'outdoors': p = t.fee === 'yes' ? 1 : 0; break;
    case 'shops': p = { market: 1, bookshop: 2, vintage: 2, records: 2, antiques: 3, 'wine shop': 2 }[kind] ?? 2; break;
    default: p = 2;
  }
  // fame alone doesn't make a pub dearer: only famous restaurants and rooftops get a step up
  if (curatedGroup === 'food' && cat === 'food' && p < 4) p += 1;
  if (curatedGroup === 'rooftops' && p < 3) p = 3;
  if (curatedGroup === 'beach') p = 4;
  return p;
}

function popularity(t, cat, intervals) {
  let p = 0;
  if (t.wikidata) p += 3;
  if (t.wikipedia) p += 3;
  if (t.website || t['contact:website'] || t.url) p += 1.5;
  let social = 0;
  for (const k of ['contact:instagram', 'instagram', 'contact:facebook', 'facebook', 'contact:tiktok', 'contact:twitter']) if (t[k]) social++;
  p += Math.min(2, social);
  if (t.opening_hours) p += 1;
  if ((cat === 'bars' || cat === 'clubs') && late(intervals)) p += 1;
  if (t['name:en']) p += 0.5;
  if (t.phone || t['contact:phone']) p += 0.3;
  if (t.check_date || t['survey:date']) p += 0.3;
  if (t.cuisine) p += 0.2;
  if (t.wheelchair) p += 0.2;
  if (t.outdoor_seating) p += 0.2;
  p += Math.min(3, Object.keys(t).length / 6);
  if (t.brand || t['brand:wikidata'] || t['brand:wikipedia']) p -= 4;
  return p;
}

function flags(t, cat, kind, intervals) {
  let f = '';
  const cu = cuisines(t);
  const veg = [t['diet:vegetarian'], t['diet:vegan']];
  const group = cat === 'clubs' || ['pub', 'beer garden', 'beach club', 'food hall', 'market', 'tapas', 'pizza', 'izakaya', 'Korean', 'barbecue', 'burgers'].includes(kind) ||
    Number(t.capacity) >= 30 || /^(yes|recommended|required)$/.test(t.reservation || '');
  const solo = ['coffee', 'sweet', 'culture', 'outdoors', 'shops'].includes(cat) || ['ramen', 'sushi', 'wine bar', 'jazz', 'noodles', 'udon', 'soba', 'café', 'specialty coffee'].includes(kind);
  if (group) f += 'G';
  if (solo) f += 'O';
  if (veg.some((v) => v === 'only') || cu.includes('vegan') || cu.includes('vegetarian')) f += 'VX';
  else if (veg.some((v) => v === 'yes')) f += 'V';
  if (t.wheelchair === 'yes') f += 'A';
  if (t.wheelchair === 'no') f += 'N';
  if (late(intervals)) f += 'L';
  if (t.outdoor_seating === 'yes' || t.beer_garden === 'yes') f += 'T';
  if (t.brand || t['brand:wikidata']) f += 'C';
  const translations = Object.keys(t).filter((k) => /^name:[a-z]{2}$/.test(k)).length;
  if ((cat === 'food' || cat === 'bars') && translations >= 3) f += 'U';
  if (t.fee === 'no') f += 'F';
  return f;
}

function searchTokens(t, kind) {
  const bits = new Set();
  for (const c of cuisines(t)) bits.add(c.replace(/_/g, ' '));
  const genre = (t['music:genre'] || t.genre || '').toLowerCase();
  for (const g of genre.split(/[;,]/)) if (g.trim()) bits.add(g.trim());
  if (t.live_music === 'yes') bits.add('live music');
  if (t.cocktails === 'yes') bits.add('cocktails');
  if (t.outdoor_seating === 'yes') bits.add('terrace');
  if (t.second_hand === 'yes' || t.second_hand === 'only' || t.shop === 'second_hand') bits.add('vintage');
  if (t['name:en'] && t['name:en'] !== t.name) bits.add(t['name:en']);
  if (t.alt_name) bits.add(t.alt_name);
  bits.delete(kind.toLowerCase());
  return [...bits].join(' ').slice(0, 120);
}

function nice(v) {
  if (v <= 0) return 0;
  if (v < 20) return Math.max(1, Math.round(v));
  const mag = 10 ** (Math.floor(Math.log10(v)) - 1);
  return Math.round(v / mag) * mag;
}

// ── student favourites ─────────────────────────────────────────────────────
// curated/<id>.json "favourites": places students abroad keep recommending ("buzz": "students") or that are big on
// TikTok and Instagram ("tiktok"), each with a line on why people love it. An entry names a mapped place by its id
// (by its name if the map data has changed since), or with "add" brings in a place the map is missing.
const BUZZ = { students: 's', tiktok: 'v' };

function attachFavourites(cityId, kept, favourites) {
  const byId = new Map(kept.map((p) => [p.id, p]));
  const missing = [];
  for (const fav of favourites) {
    if (!BUZZ[fav.buzz] || !fav.why) throw new Error(`${cityId} favourite ${fav.name}: needs "buzz" (students or tiktok) and "why"`);
    if (fav.add) continue;
    let p = byId.get(fav.id);
    if (!p) {
      const key = normalize(fav.name);
      const same = kept.filter((q) => normalize(q.name) === key || normalize(readableName(q.tags) || '') === key);
      if (same.length === 1) p = same[0];
    }
    if (p) p.fav = fav;
    else missing.push(fav.name);
  }
  return { added: favourites.filter((f) => f.add), missing };
}

// ── curated matching ───────────────────────────────────────────────────────

const GROUP_CATS = {
  clubs: ['clubs', 'bars'],
  bars: ['bars', 'clubs', 'food'],
  rooftops: ['bars', 'food', 'clubs', 'coffee'],
  beach: ['bars', 'food', 'clubs', 'outdoors'],
  food: ['food', 'shops', 'sweet', 'bars', 'coffee'],
  brunch: ['food', 'coffee', 'sweet'],
  coffee: ['coffee', 'sweet', 'food'],
  live: ['clubs', 'bars', 'culture'],
};
const GROUP_PLACE = {
  clubs: (p) => ({ cat: 'clubs', kind: p.kind === 'techno club' || p.kind === 'jazz' ? p.kind : 'club' }),
  bars: (p) => ({ cat: p.cat === 'clubs' ? 'clubs' : 'bars', kind: p.cat === 'bars' || p.cat === 'clubs' ? p.kind : 'bar' }),
  rooftops: () => ({ cat: 'bars', kind: 'rooftop' }),
  beach: () => ({ cat: 'bars', kind: 'beach club' }),
  food: (p) => ({ cat: p.cat === 'shops' || p.cat === 'sweet' ? p.cat : 'food', kind: p.cat === 'food' ? p.kind : p.kind }),
  brunch: () => ({ cat: 'food', kind: 'brunch' }),
  coffee: (p) => ({ cat: 'coffee', kind: p.kind === 'brunch café' ? p.kind : 'specialty coffee' }),
  live: (p) => ({ cat: 'clubs', kind: p.kind === 'jazz' ? 'jazz' : 'live music' }),
};

function matchCurated(city, candidates, curated, cityNames) {
  const results = [];
  if (!curated) return results;
  const byName = new Map(), byCompact = new Map(), byFull = new Map();
  const add = (key, p) => {
    if (!key) return;
    if (!byName.has(key)) byName.set(key, []);
    byName.get(key).push(p);
    // "Toni 2" and "Toni2" are the same bar: also index without spaces
    const c = key.replace(/ /g, '');
    if (!byCompact.has(c)) byCompact.set(c, []);
    if (!byCompact.get(c).includes(p)) byCompact.get(c).push(p);
  };
  for (const p of candidates) {
    for (const v of [p.name, p.tags['name:en'], p.tags.alt_name].filter(Boolean)) {
      for (const part of v.split(';')) {
        const f = fullName(part);
        if (!f) continue;
        if (!byFull.has(f)) byFull.set(f, []);
        if (!byFull.get(f).includes(p)) byFull.get(f).push(p);
      }
    }
    add(p.norm, p);
    for (const k of ['name:en', 'alt_name', 'short_name', 'official_name', 'old_name']) {
      const v = p.tags[k];
      if (v) for (const part of v.split(';')) { const n = normalize(part); if (n && n !== p.norm) add(n, p); }
    }
  }
  const taken = new Set();
  const centreZone = (p) => city.circles.some(([la, lo, r]) => dist(la, lo, p.lat, p.lon) <= Math.min(3000, r * 0.8));
  const rank = (group) => (a, b) => {
    const ca = GROUP_CATS[group].includes(a.cat) ? 1 : 0, cb = GROUP_CATS[group].includes(b.cat) ? 1 : 0;
    if (ca !== cb) return cb - ca;
    if (Math.abs(a.pop - b.pop) > 0.5) return b.pop - a.pop;
    return a.d - b.d;
  };
  for (const group of Object.keys(GROUP_CATS)) {
    for (const raw of curated[group] || []) {
      // "Sobrino de Botín|Botín": the first name is the one we know it by, the rest are how it may be mapped
      // A leading "=" means exact names only: never guess by prefix ("=Connaught Bar" must not become "The Connaught Grill")
      const exactOnly = String(raw).trim().startsWith('=');
      const alts = String(raw).trim().replace(/^=/, '').split('|').map((x) => x.trim()).filter(Boolean);
      const name = alts[0];
      const entry = { group, name, how: null, id: null, osmName: null };
      results.push(entry);
      const keys = alts.map(normalize).filter((n) => n && n.length >= 3 && !GENERIC.has(n) && !cityNames.has(n));
      // exact whole-name match ("The Palace Bar", "Café Central"): two words or more, one place only, right kind of place
      const fulls = alts.map(fullName).filter((f) => f.includes(' ') && f.length >= 6 && !cityNames.has(f));
      let fullPool = [];
      for (const f of fulls) {
        const ps = (byFull.get(f) || []).filter((p) => !taken.has(p.id));
        if (ps.length === 1 && GROUP_CATS[group].includes(ps[0].cat)) { fullPool = ps; break; }
      }
      if (!keys.length && !fullPool.length) { entry.how = 'too-generic'; continue; }
      // an exact name match in an unrelated category (a museum sharing a bar's name) is not trusted
      // (clubs and gig venues often live in old theatres, which OSM tags as theatres: allow those)
      const trusted = (p) => GROUP_CATS[group].includes(p.cat) || !['culture', 'outdoors', 'shops'].includes(p.cat) ||
        ((group === 'clubs' || group === 'live') && ['theatre', 'arts centre'].includes(p.kind));
      let pool = [], how = 'exact';
      for (const n of keys) {
        // skip names that only match an unrelated kind of place, so the next alternative name gets its turn
        pool = (byName.get(n) || byCompact.get(n.replace(/ /g, '')) || []).filter((p) => !taken.has(p.id) && trusted(p));
        if (pool.length) break;
      }
      if (!pool.length && fullPool.length) { pool = fullPool; how = 'full'; }
      if (!pool.length && !exactOnly) {
        how = 'prefix';
        for (const n of keys) {
          if (n.length < 5) continue;
          pool = candidates.filter((p) => !taken.has(p.id) && p.norm.length >= 4 && GROUP_CATS[group].includes(p.cat) && centreZone(p) &&
            (p.norm.startsWith(n + ' ') || n.startsWith(p.norm + ' ')) && !GENERIC.has(p.norm));
          // A prefix match must be unambiguous: if several distinct names match, skip.
          const names = new Set(pool.map((p) => p.norm));
          if (names.size > 1) pool = [];
          if (pool.length) break;
        }
      }
      if (!pool.length) continue;
      pool.sort(rank(group));
      const best = pool[0];
      if (!trusted(best)) continue;
      taken.add(best.id);
      entry.how = how;
      entry.id = best.id;
      entry.osmName = best.name;
      best.curated = group;
      best.label = name; // shown when the mapped name is in a script the reader may not know
      const re = GROUP_PLACE[group](best);
      best.cat = re.cat;
      best.kind = re.kind;
    }
  }
  return results;
}

// ── neighbourhoods ─────────────────────────────────────────────────────────

function deriveAreas(city, placeNodes, places) {
  const levels = new Set(city.areaLevels);
  let cands = placeNodes.filter((n) => levels.has(n.tags.place)).map((n) => ({ ...n, label: areaName(n.tags, city) })).filter((n) => n.label);
  // a city can name its own neighbourhood points where the mapped ones are street blocks (Kyoto) or missing
  // (Chiang Mai); each is checked against the places mapped around it
  for (const [label, lat, lon] of city.areaPoints ?? []) cands.push({ tags: { place: 'quarter' }, lat, lon, label });
  // "The New North - South part" is a piece of "The New North", which is also mapped
  const stem = (s) => s.replace(/^The\s+/i, '').toLowerCase();
  const labels = new Set(cands.map((c) => stem(c.label)));
  cands = cands.filter((c) => !c.label.includes(' - ') || !labels.has(stem(c.label.split(' - ')[0])));
  // de-duplicate identical names (keep the higher-level one)
  const levelRank = { town: 0, village: 1, suburb: 2, quarter: 3, neighbourhood: 4 };
  const seen = new Map();
  for (const c of cands) {
    const k = normalize(c.label) || c.label;
    const prev = seen.get(k);
    if (!prev || levelRank[c.tags.place] < levelRank[prev.tags.place]) seen.set(k, c);
  }
  cands = [...seen.values()];
  if (!cands.length) return { areas: [], nearest: () => -1 };
  // a city can ask for a shorter reach: Toledo's old town has no neighbourhood mapped, and none is better than
  // naming the suburb across the river
  const reach = city.areaReach ?? 3500;
  const nearestIn = (list, lat, lon) => {
    let best = -1, bd = Infinity;
    list.forEach((c, i) => { const d = dist(lat, lon, c.lat, c.lon); if (d < bd) { bd = d; best = i; } });
    return bd <= reach ? best : -1;
  };
  const assignTo = (list) => places.map((p) => nearestIn(list, p.lat, p.lon));
  let current = cands;
  for (let iter = 0; iter < 3; iter++) {
    const asg = assignTo(current);
    const score = current.map(() => 0);
    asg.forEach((a, i) => { if (a >= 0) score[a] += places[i].curated ? 3 : 1; });
    current.forEach((c, i) => { if (c.tags.wikidata) score[i] *= 1.2; });
    let order = current.map((c, i) => ({ c, s: score[i] })).filter((x) => x.s >= 4).sort((a, b) => b.s - a.s);
    if (order.length < 20) order = current.map((c, i) => ({ c, s: score[i] })).filter((x) => x.s >= 2).sort((a, b) => b.s - a.s);
    // keep well-separated areas
    const kept = [];
    for (const o of order) {
      if (kept.length >= 36) break;
      if (kept.some((k) => dist(k.c.lat, k.c.lon, o.c.lat, o.c.lon) < 300)) continue;
      kept.push(o);
    }
    current = kept.map((k) => k.c);
  }
  const asg = assignTo(current);
  const counts = current.map(() => 0);
  asg.forEach((a) => { if (a >= 0) counts[a]++; });
  const areas = current.map((c, i) => ({ n: c.label, y: +c.lat.toFixed(5), x: +c.lon.toFixed(5), c: counts[i] }));
  return { areas, asg, nearest: (lat, lon) => nearestIn(current, lat, lon) };
}

// ── main build ─────────────────────────────────────────────────────────────

async function loadRaw(id) {
  try { return JSON.parse(await fs.readFile(path.join(CACHE, `${id}.json`), 'utf8')); } catch {}
  // still downloading: merge the pieces that have arrived
  const dir = path.join(CACHE, 'parts', id);
  const files = (await fs.readdir(dir)).filter((f) => f.endsWith('.json'));
  const seen = new Set();
  const elements = [];
  for (const f of files) {
    for (const el of JSON.parse(await fs.readFile(path.join(dir, f), 'utf8')).elements) {
      if (seen.has(el.type + el.id)) continue;
      seen.add(el.type + el.id);
      elements.push(el);
    }
  }
  return { elements, partial: files.length, _fetched: { at: new Date().toISOString(), partial: true } };
}

async function buildCity(city, cityNames) {
  const raw = await loadRaw(city.id);
  let curated = null;
  try { curated = JSON.parse(await fs.readFile(path.join(CURATED, `${city.id}.json`), 'utf8')); } catch {}
  const [cLat, cLon] = city.circles[0];
  const placeNodes = [];
  const candidates = [];
  const stayCands = [];
  let disused = 0, outside = 0;
  for (const el of raw.elements) {
    const t = el.tags || {};
    const lat = el.lat ?? el.center?.lat, lon = el.lon ?? el.center?.lon;
    if (lat == null || lon == null || !t.name) continue;
    const d = Math.min(...city.circles.map(([la, lo]) => dist(la, lo, lat, lon)));
    const inside = city.circles.some(([la, lo, r]) => dist(la, lo, lat, lon) <= r * 1.05);
    const areaNode = t.place && !t.amenity && !t.shop && !t.leisure &&
      (!t.tourism || (t.tourism === 'attraction' && ['suburb', 'quarter', 'neighbourhood', 'town', 'village'].includes(t.place)));
    if (areaNode) { placeNodes.push({ tags: t, lat, lon }); continue; }
    if (!inside) { outside++; continue; }
    if (isDisused(t)) { disused++; continue; }
    const sk = stayKind(t);
    if (sk) {
      if (readable(readableName(t))) {
        stayCands.push({ id: el.type[0] + el.id, name: readableName(t).trim(), norm: normalize(t.name) || t.name.toLowerCase(), tags: t, lat, lon, ...sk, pop: popularity(t, 'stays', null) });
      }
      continue;
    }
    const cls = classify(t);
    if (!cls) continue;
    const intervals = safeParseHours(t.opening_hours);
    candidates.push({
      id: el.type[0] + el.id, osm: `${el.type}/${el.id}`, name: t.name.trim(), norm: normalize(t.name), tags: t, lat, lon,
      d: Math.round(d), cat: cls.cat, kind: cls.kind, intervals, pop: popularity(t, cls.cat, intervals),
    });
  }
  // de-duplicate: same normalised name within 80 m (a venue mapped as point and building)
  candidates.sort((a, b) => Object.keys(b.tags).length - Object.keys(a.tags).length);
  const kept = [];
  const grid = new Map();
  let dupes = 0;
  for (const p of candidates) {
    const key = p.norm || p.name.toLowerCase();
    const bucket = grid.get(key) || [];
    const twin = bucket.find((q) => dist(q.lat, q.lon, p.lat, p.lon) < 80);
    if (twin) {
      dupes++;
      if (!twin.tags.opening_hours && p.tags.opening_hours) { twin.tags.opening_hours = p.tags.opening_hours; twin.intervals = p.intervals; }
      continue;
    }
    bucket.push(p);
    grid.set(key, bucket);
    kept.push(p);
  }
  const matches = matchCurated(city, kept, curated, cityNames);
  const favs = attachFavourites(city.id, kept, curated?.favourites ?? []);

  // quotas: by popularity within category, curated matches and favourites always kept
  const quota = QUOTA[city.size];
  const selected = [];
  const counts = {};
  for (const cat of CATS) {
    // a name only in a script the reader may not know (Tokyo: kanji with no romaji mapped) makes a card nobody can use
    const inCat = kept.filter((p) => p.cat === cat && (p.curated || p.fav || readable(readableName(p.tags))));
    inCat.sort((a, b) => (b.curated ? 1000 : 0) + b.pop - ((a.curated ? 1000 : 0) + a.pop) || a.d - b.d);
    const chosen = inCat.filter((p, i) => p.curated || p.fav || i < quota[cat]);
    // the bottom of very long tails (undocumented, unnamed-kind places) is trimmed further
    counts[cat] = { available: inCat.length, kept: chosen.length };
    selected.push(...chosen);
  }

  // popularity percentile within category and overall rank
  for (const cat of CATS) {
    const list = selected.filter((p) => p.cat === cat).sort((a, b) => a.pop - b.pop);
    list.forEach((p, i) => { p.q = list.length > 1 ? Math.round((i / (list.length - 1)) * 100) : 50; });
  }
  selected.sort((a, b) => (b.curated ? 1000 : 0) + b.pop - ((a.curated ? 1000 : 0) + a.pop));
  selected.forEach((p, i) => { p.r = i + 1; });

  const { areas, asg, nearest } = deriveAreas(city, placeNodes, selected);
  selected.forEach((p, i) => { p.area = asg ? asg[i] : -1; });

  // nightlife areas: where bars and clubs (weighted by fame and late hours) cluster
  const night = areas.map(() => 0);
  for (const p of selected) {
    if (p.area < 0 || (p.cat !== 'bars' && p.cat !== 'clubs')) continue;
    let w = p.cat === 'clubs' ? 1.5 : 1;
    if (p.curated) w *= 3;
    if (late(p.intervals)) w *= 1.3;
    night[p.area] += w;
  }
  const nightOrder = night.map((s, i) => ({ s, i })).sort((a, b) => b.s - a.s);
  const top = nightOrder[0]?.s || 0;
  const nightlife = nightOrder.filter((x, idx) => idx < 5 && x.s > 0 && (idx < 3 || x.s >= top * 0.35)).map((x) => x.i);

  // prices
  const fx = FX_PER_EUR[city.currency];
  const bands = {};
  for (const cat of CATS) {
    const s = SPEND[cat];
    bands[cat] = s.map((v, L) => {
      if (L === 0) return [0, 0];
      const lo = L === 1 ? v * 0.6 : (s[L - 1] + v) / 2;
      const hi = L === 4 ? v * 1.6 : (v + s[L + 1]) / 2;
      return [nice(lo * city.cost * fx), nice(hi * city.cost * fx)];
    });
  }
  const places = selected.map((p) => {
    const level = priceLevel(p.cat, p.kind, p.tags, p.curated);
    const rec = {
      i: p.id, n: (readable(readableName(p.tags)) ? readableName(p.tags) : p.label ?? p.name).trim(), c: p.cat, k: p.kind, a: p.area,
      y: +p.lat.toFixed(5), x: +p.lon.toFixed(5), d: p.d, p: level,
      e: nice(SPEND[p.cat][level] * city.cost * fx), r: p.r, q: p.q,
    };
    if (rec.n !== p.name) rec.l = p.name; // the name as written locally, shown on the place card
    if (p.tags.opening_hours) rec.h = p.tags.opening_hours.slice(0, 160);
    if (p.intervals) rec.w = p.intervals;
    let f = flags(p.tags, p.cat, p.kind, p.intervals);
    if (p.curated) f = 'WS' + f.replace('C', '');
    if (f) rec.f = f;
    if (p.curated) rec.g = p.curated;
    const tok = searchTokens(p.tags, p.kind);
    if (tok) rec.t = tok;
    if (p.fav) { rec.b = p.fav.why; rec.z = BUZZ[p.fav.buzz]; }
    return rec;
  });
  // favourites the map is missing (Bunkers del Carmel, Golden Gai) go last, ranked like a top-ten place
  for (const fav of favs.added) {
    // "spend" is a checked price per head in local money (Széchenyi Baths' ticket); otherwise the price level's estimate
    const { category: c, kind: k, lat, lon, price = 0, spend, flags: f } = fav.add;
    places.push({
      i: fav.id, n: fav.name, c, k, a: nearest(lat, lon), y: +lat.toFixed(5), x: +lon.toFixed(5),
      d: Math.round(Math.min(...city.circles.map(([la, lo]) => dist(la, lo, lat, lon)))), p: price,
      e: spend ?? nice(SPEND[c][price] * city.cost * fx), r: 10, q: 95, ...(f ? { f } : {}), b: fav.why, z: BUZZ[fav.buzz],
    });
  }

  // places to sleep: the same hostel mapped as a point and a building counts once; best documented per style
  stayCands.sort((a, b) => b.pop - a.pop);
  const stayKept = [];
  for (const p of stayCands) {
    if (stayKept.some((q) => q.norm === p.norm && dist(q.lat, q.lon, p.lat, p.lon) < 80)) continue;
    stayKept.push(p);
  }
  const stays = [0, 1, 2].flatMap((style) => stayKept.filter((p) => p.s === style).slice(0, STAY_QUOTA[city.size]))
    .map((p, i) => {
      const rec = { i: p.id, n: p.name, k: p.k, s: p.s, a: nearest(p.lat, p.lon), y: +p.lat.toFixed(5), x: +p.lon.toFixed(5), r: i + 1 };
      if (p.st) rec.st = p.st;
      const web = p.tags.website || p.tags['contact:website'] || p.tags.url;
      if (web && /^https:\/\/[^\s]+$/.test(web)) rec.w = web;
      return rec;
    });

  const hoursKnown = selected.filter((p) => p.tags.opening_hours).length;
  const hoursParsed = selected.filter((p) => p.intervals).length;
  const out = {
    id: city.id, name: city.name, country: city.country, region: city.region, tz: city.tz, currency: city.currency,
    cost: city.cost, center: [cLat, cLon], circles: city.circles, built: new Date().toISOString().slice(0, 10),
    fetched: raw._fetched?.at?.slice(0, 10) ?? null, credit: '© OpenStreetMap contributors', license: 'ODbL',
    bands, areas, nightlife, places,
    ...(stays.length ? { stays } : {}),
  };
  await fs.writeFile(path.join(OUT, `${city.id}.json`), JSON.stringify(out));
  const size = Buffer.byteLength(JSON.stringify(out));
  return {
    city, out, size, counts, matches, favMissing: favs.missing, disused, dupes, outside, partial: !!raw.partial,
    hours: { known: hoursKnown, parsed: hoursParsed },
  };
}

async function main() {
  const ids = process.argv.slice(2).filter((a) => !a.startsWith('--'));
  await fs.mkdir(OUT, { recursive: true });
  await fs.mkdir(REPORTS, { recursive: true });
  const cityNames = new Set(CITIES.flatMap((c) => [normalize(c.name), normalize(c.id.replace(/-/g, ' '))]));
  const cached = new Set((await fs.readdir(CACHE)).filter((f) => f.endsWith('.json')).map((f) => f.slice(0, -5)));
  if (process.argv.includes('--partial')) {
    try {
      for (const d of await fs.readdir(path.join(CACHE, 'parts'))) {
        if ((await fs.readdir(path.join(CACHE, 'parts', d))).some((f) => f.endsWith('.json'))) cached.add(d);
      }
    } catch {}
  }
  const list = CITIES.filter((c) => cached.has(c.id) && (!ids.length || ids.includes(c.id)));
  const results = [];
  for (const city of list) {
    try {
      const r = await buildCity(city, cityNames);
      results.push(r);
      const m = r.matches.filter((x) => x.id).length;
      console.log(`${r.partial ? '…' : '✓'} ${city.id.padEnd(16)} ${String(r.out.places.length).padStart(5)} places  bars ${String(r.counts.bars.kept).padStart(4)}  clubs ${String(r.counts.clubs.kept).padStart(4)}  well known ${m}/${r.matches.length}  areas ${r.out.areas.length}  ${(r.size / 1024).toFixed(0)} KB`);
    } catch (err) {
      console.log(`✗ ${city.id}: ${err.stack}`);
    }
  }

  // index: merge with any previously built cities not rebuilt this run
  let index = { cities: [] };
  try { index = JSON.parse(await fs.readFile(path.join(OUT, 'index.json'), 'utf8')); } catch {}
  const byId = new Map(index.cities.map((c) => [c.id, c]));
  for (const r of results) {
    byId.set(r.city.id, {
      id: r.city.id, name: r.city.name, country: r.city.country, region: r.city.region, tz: r.city.tz,
      currency: r.city.currency, cost: r.city.cost, center: r.out.center, places: r.out.places.length,
      areas: r.out.areas.length, wellKnown: r.matches.filter((x) => x.id).length, kb: Math.round(r.size / 1024),
      ...(r.partial ? { partial: true } : {}),
    });
  }
  const order = CITIES.map((c) => c.id);
  const cities = [...byId.values()].filter((c) => order.includes(c.id)).sort((a, b) => order.indexOf(a.id) - order.indexOf(b.id));
  const pending = CITIES.filter((c) => !byId.has(c.id)).map((c) => ({ id: c.id, name: c.name, country: c.country, region: c.region }));
  await fs.writeFile(path.join(OUT, 'index.json'), JSON.stringify({
    built: new Date().toISOString().slice(0, 10), fxPerEur: FX_PER_EUR, fxDate: FX_DATE,
    credit: '© OpenStreetMap contributors', cities, pending,
  }, null, 1));

  // reports (merge per-city sections with earlier runs)
  let unmatched = {};
  try { unmatched = JSON.parse(await fs.readFile(path.join(REPORTS, 'unmatched.json'), 'utf8')); } catch {}
  let sections = {};
  try { sections = JSON.parse(await fs.readFile(path.join(REPORTS, 'coverage.json'), 'utf8')); } catch {}
  for (const r of results) {
    unmatched[r.city.id] = r.matches.filter((x) => !x.id).map((x) => ({ group: x.group, name: x.name, reason: x.how === 'too-generic' ? 'too generic to match safely' : 'not found in OSM' }))
      .concat(r.favMissing.map((name) => ({ group: 'favourites', name, reason: 'not found in OSM' })));
    const m = r.matches.filter((x) => x.id);
    sections[r.city.id] = {
      name: r.city.name, places: r.out.places.length, counts: r.counts, wellKnown: m.length, curated: r.matches.length,
      prefix: m.filter((x) => x.how === 'prefix').map((x) => `${x.name} → ${x.osmName}`),
      areas: r.out.areas.length, nightlife: r.out.nightlife.map((i) => r.out.areas[i].n),
      hours: r.hours, disused: r.disused, dupes: r.dupes, kb: Math.round(r.size / 1024),
    };
  }
  await fs.writeFile(path.join(REPORTS, 'unmatched.json'), JSON.stringify(unmatched, null, 1));
  await fs.writeFile(path.join(REPORTS, 'coverage.json'), JSON.stringify(sections, null, 1));
  const lines = [
    '# Place data coverage report', '',
    `Built ${new Date().toISOString().slice(0, 10)}. Data © OpenStreetMap contributors (ODbL).`, '',
    '| City | Places | Bars | Clubs & music | Well known matched | Areas | Where people go out | Hours parsed |',
    '|---|---:|---:|---:|---:|---:|---|---:|',
  ];
  for (const id of order) {
    const s = sections[id];
    if (!s) continue;
    lines.push(`| ${s.name} | ${s.places} | ${s.counts.bars.kept} | ${s.counts.clubs.kept} | ${s.wellKnown}/${s.curated} | ${s.areas} | ${s.nightlife.join(', ')} | ${s.hours.known ? Math.round((s.hours.parsed / s.hours.known) * 100) : 0}% |`);
  }
  if (pending.length) lines.push('', `Not yet fetched: ${pending.map((p) => p.name).join(', ')}.`);
  lines.push('', '## Curated names not found', '', 'Check these by hand, or add them to OpenStreetMap.', '');
  for (const id of order) {
    const u = unmatched[id];
    if (!u || !u.length) continue;
    lines.push(`**${sections[id]?.name || id}**: ${u.map((x) => `${x.name} (${x.group}${x.reason.startsWith('too') ? ', too generic' : ''})`).join(', ')}`, '');
  }
  lines.push('## Prefix matches (review)', '');
  for (const id of order) {
    const s = sections[id];
    if (s?.prefix?.length) lines.push(`**${s.name}**: ${s.prefix.join('; ')}`, '');
  }
  await fs.writeFile(path.join(REPORTS, 'coverage.md'), lines.join('\n'));
  console.log(`\nWrote ${results.length} cities, index.json and reports/coverage.md`);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) main();
