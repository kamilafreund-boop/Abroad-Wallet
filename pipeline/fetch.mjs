#!/usr/bin/env node
// Step 1 of the place-data pipeline: fetch raw OpenStreetMap data per city via Overpass.
//
//   node pipeline/fetch.mjs                 fetch every city not yet cached
//   node pipeline/fetch.mjs madrid lisbon   fetch only these cities (in this order)
//   node pipeline/fetch.mjs --force madrid  refetch even if cached
//   node pipeline/fetch.mjs --stays         add the places-to-sleep pieces to cities already cached
//
// Each city is fetched as several small queries: nightlife & culture and outdoors & shops
// per area, and the dense categories (cafés, restaurants) in tiles of about 3 km. Every
// piece is cached in pipeline/cache/parts/<id>/ as it arrives, so an interrupted run picks
// up where it stopped, and the merged result goes to pipeline/cache/<id>.json.
//
// Politeness: one request at a time, a pause between requests, exponential backoff with
// jitter on errors and 429/504s, and a descriptive User-Agent.

import fs from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { CITIES } from './cities.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const CACHE = path.join(HERE, 'cache');
const UA = 'SemesterWallet-build/1.0 (offline place-data pipeline; one request at a time)';
// Public Overpass instances. Set OVERPASS_URL to use another (or your own) server.
const MIRRORS = process.env.OVERPASS_URL ? [process.env.OVERPASS_URL] : [
  'https://maps.mail.ru/osm/tools/overpass/api/interpreter',
];
const PAUSE_MS = 2500;
const MAX_TRIES = 7;
const TILE_M = 3000;

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function bbox([lat, lon, r]) {
  const dLat = r / 111320;
  const dLon = r / (111320 * Math.cos((lat * Math.PI) / 180));
  return [lat - dLat, lon - dLon, lat + dLat, lon + dLon];
}

function tiles(circle) {
  const [s, w, n, e] = bbox(circle);
  const k = Math.max(1, Math.ceil((2 * circle[2]) / TILE_M));
  const out = [];
  for (let i = 0; i < k; i++) {
    for (let j = 0; j < k; j++) {
      out.push([s + ((n - s) * i) / k, w + ((e - w) * j) / k, s + ((n - s) * (i + 1)) / k, w + ((e - w) * (j + 1)) / k]);
    }
  }
  return out;
}

const fmt = (b) => b.map((v) => v.toFixed(5)).join(',');
const wrap = (body) => `[out:json][timeout:170];\n(\n${body}\n);\nout tags center qt;`;

export function buildQueries(city) {
  const qs = [];
  for (const c of city.circles) {
    const b = fmt(bbox(c));
    qs.push(wrap(`nwr["amenity"~"^(bar|pub|nightclub|biergarten|music_venue|concert_hall|theatre|arts_centre|cinema)$"]["name"](${b});`));
    qs.push(wrap([
      `nwr["tourism"~"^(museum|gallery|viewpoint)$"]["name"](${b});`,
      `nwr["leisure"~"^(park|garden|beach_resort|nature_reserve)$"]["name"](${b});`,
      `nwr["natural"="beach"]["name"](${b});`,
      `nwr["shop"~"^(books|second_hand|pastry|confectionery|chocolate|bakery|music|antiques|wine)$"]["name"](${b});`,
      `nwr["shop"="clothes"]["second_hand"~"^(yes|only)$"]["name"](${b});`,
      `node["place"~"^(suburb|quarter|neighbourhood|town|village)$"]["name"](${b});`,
      // some neighbourhoods are mapped only as outlines (Venice's sestieri): take those too, by their centre
      `way["place"~"^(suburb|quarter|neighbourhood)$"]["name"](${b});`,
      `relation["place"~"^(suburb|quarter|neighbourhood)$"]["name"](${b});`,
      `nwr["amenity"="marketplace"]["name"](${b});`,
    ].join('\n')));
    for (const t of tiles(c)) {
      const tb = fmt(t);
      qs.push(wrap(`nwr["amenity"~"^(cafe|ice_cream|fast_food|food_court)$"]["name"](${tb});`));
      qs.push(wrap(`nwr["amenity"="restaurant"]["name"](${tb});`));
    }
  }
  // places to sleep, for the trip planner (kept apart from the places to go). Last, so the cached pieces of the
  // queries above keep their numbers: to add stays to a city already fetched, delete only cache/<id>.json
  // and fetch it again; just these new pieces are downloaded.
  for (const c of city.circles) {
    qs.push(wrap(`nwr["tourism"~"^(hostel|guest_house|hotel|motel|apartment)$"]["name"](${fmt(bbox(c))});`));
  }
  return qs;
}

async function runQuery(city, query, label) {
  let lastErr;
  for (let attempt = 0; attempt < MAX_TRIES; attempt++) {
    const mirror = MIRRORS[attempt % MIRRORS.length];
    const t0 = Date.now();
    try {
      const res = await fetch(mirror, {
        method: 'POST',
        headers: { 'User-Agent': UA, 'Content-Type': 'application/x-www-form-urlencoded' },
        body: 'data=' + encodeURIComponent(query),
        signal: AbortSignal.timeout(200_000),
      });
      const text = await res.text();
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      if (!text.trimStart().startsWith('{')) throw new Error(`Not JSON (${text.slice(0, 60).replace(/\s+/g, ' ')})`);
      const json = JSON.parse(text);
      if (json.remark && /runtime error|timed out|out of memory/i.test(json.remark)) throw new Error(json.remark.slice(0, 120));
      if (!Array.isArray(json.elements)) throw new Error('No elements array returned');
      json._fetched = { at: new Date().toISOString(), mirror, ms: Date.now() - t0 };
      return json;
    } catch (err) {
      lastErr = err;
      const wait = Math.min(180_000, 20_000 * 2 ** attempt) + Math.random() * 5000;
      console.log(`  ! ${city.id}/${label} attempt ${attempt + 1} failed after ${Math.round((Date.now() - t0) / 1000)}s: ${String(err.message).slice(0, 120)}; waiting ${Math.round(wait / 1000)}s`);
      await sleep(wait);
    }
  }
  throw lastErr;
}

async function fetchCity(city, force) {
  const partsDir = path.join(CACHE, 'parts', city.id);
  if (force) await fs.rm(partsDir, { recursive: true, force: true });
  await fs.mkdir(partsDir, { recursive: true });
  const seen = new Set();
  const elements = [];
  const queries = buildQueries(city);
  let meta = null;
  for (let i = 0; i < queries.length; i++) {
    const file = path.join(partsDir, `${i}.json`);
    let json;
    try { json = JSON.parse(await fs.readFile(file, 'utf8')); } catch {
      json = await runQuery(city, queries[i], `q${i + 1}/${queries.length}`);
      await fs.writeFile(file, JSON.stringify(json));
      await sleep(PAUSE_MS);
    }
    meta = meta || json;
    for (const el of json.elements) {
      const key = el.type + el.id;
      if (seen.has(key)) continue;
      seen.add(key);
      elements.push(el);
    }
  }
  return { version: meta.version, osm3s: meta.osm3s, elements, _fetched: { at: new Date().toISOString(), mirror: meta._fetched?.mirror, queries: queries.length } };
}

async function main() {
  const args = process.argv.slice(2);
  const force = args.includes('--force');
  // --stays: rebuild every cached city from its saved pieces, downloading only the pieces it's missing
  // (all of them for a city whose pieces were deleted)
  const stays = args.includes('--stays');
  const ids = args.filter((a) => !a.startsWith('--'));
  const list = ids.length ? ids.map((id) => CITIES.find((c) => c.id === id)).filter(Boolean) : CITIES;
  await fs.mkdir(CACHE, { recursive: true });
  let done = 0;
  const failed = [];
  for (const city of list) {
    const file = path.join(CACHE, `${city.id}.json`);
    if (!force && !stays) {
      try { await fs.access(file); done++; console.log(`= ${city.id} cached`); continue; } catch {}
    }
    const t0 = Date.now();
    console.log(`→ ${city.id} (${buildQueries(city).length} queries)`);
    try {
      const json = await fetchCity(city, force);
      await fs.writeFile(file, JSON.stringify(json));
      done++;
      console.log(`✓ ${city.id}: ${json.elements.length} elements in ${Math.round((Date.now() - t0) / 1000)}s  [${done}/${list.length}]`);
    } catch (err) {
      failed.push(city.id);
      console.log(`✗ ${city.id}: ${err.message}`);
    }
  }
  console.log(`\nDone: ${done}/${list.length} cached.${failed.length ? ' Failed: ' + failed.join(', ') : ''}`);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) main();
