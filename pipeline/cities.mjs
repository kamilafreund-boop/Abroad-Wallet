// City configuration for the place-data pipeline.
//
// Each city has one or more circles [lat, lon, radiusMetres]. The first circle is the
// "centre" used for distances. Islands, coasts and regions use several circles so the
// towns people actually visit are all covered.
//
// cost: per-city cost multiplier relative to Madrid = 1.0, in euro terms. It scales the
// estimated spend per head. These were set by comparing typical menu prices per category
// (coffee, a set lunch, a mid-range dinner, a beer, a cocktail, club entry) and are
// estimates, labelled as such everywhere in the app.
//
// size: "big" cities get the full category quotas (≈450 bars, 200+ clubs & music venues);
// "mid" and "small" get proportionally smaller ones.
//
// areaLevels: which OSM place nodes count as neighbourhoods. Regions use towns/villages.

const N = ['suburb', 'quarter', 'neighbourhood'];
const T = ['town', 'village', 'suburb', 'quarter', 'neighbourhood'];

export const CITIES = [
  // ── Europe ────────────────────────────────────────────────────────────────
  { id: 'london', name: 'London', country: 'United Kingdom', region: 'Europe', tz: 'Europe/London', currency: 'GBP', cost: 1.45, size: 'big', areaLevels: N, circles: [[51.5115, -0.1160, 6500]] },
  { id: 'paris', name: 'Paris', country: 'France', region: 'Europe', tz: 'Europe/Paris', currency: 'EUR', cost: 1.35, size: 'big', areaLevels: N, circles: [[48.8590, 2.3470, 5000]] },
  { id: 'madrid', name: 'Madrid', country: 'Spain', region: 'Europe', tz: 'Europe/Madrid', currency: 'EUR', cost: 1.0, size: 'big', areaLevels: N, circles: [[40.4200, -3.7030, 4200]] },
  { id: 'barcelona', name: 'Barcelona', country: 'Spain', region: 'Europe', tz: 'Europe/Madrid', currency: 'EUR', cost: 1.1, size: 'big', areaLevels: N, circles: [[41.3880, 2.1690, 4500]] },
  { id: 'seville', name: 'Seville', country: 'Spain', region: 'Europe', tz: 'Europe/Madrid', currency: 'EUR', cost: 0.85, size: 'mid', areaLevels: N, circles: [[37.3890, -5.9900, 3200]] },
  { id: 'valencia', name: 'Valencia', country: 'Spain', region: 'Europe', tz: 'Europe/Madrid', currency: 'EUR', cost: 0.85, size: 'mid', areaLevels: N, circles: [[39.4700, -0.3760, 4800]] },
  { id: 'granada', name: 'Granada', country: 'Spain', region: 'Europe', tz: 'Europe/Madrid', currency: 'EUR', cost: 0.75, size: 'mid', areaLevels: N, circles: [[37.1765, -3.5980, 2600]] },
  { id: 'malaga', name: 'Málaga', country: 'Spain', region: 'Europe', tz: 'Europe/Madrid', currency: 'EUR', cost: 0.9, size: 'mid', areaLevels: N, circles: [[36.7210, -4.4210, 3600]] },
  { id: 'marbella', name: 'Marbella', country: 'Spain', region: 'Europe', tz: 'Europe/Madrid', currency: 'EUR', cost: 1.3, size: 'small', areaLevels: T, circles: [[36.5100, -4.8850, 4000], [36.4870, -4.9530, 2500]] },
  { id: 'san-sebastian', name: 'San Sebastián', country: 'Spain', region: 'Europe', tz: 'Europe/Madrid', currency: 'EUR', cost: 1.15, size: 'mid', areaLevels: N, circles: [[43.3183, -1.9812, 3000]] },
  { id: 'toledo', name: 'Toledo', country: 'Spain', region: 'Europe', tz: 'Europe/Madrid', currency: 'EUR', cost: 0.85, size: 'small', areaLevels: N, areaReach: 1500, circles: [[39.8575, -4.0240, 2200]] },
  { id: 'ibiza', name: 'Ibiza', country: 'Spain', region: 'Europe', tz: 'Europe/Madrid', currency: 'EUR', cost: 1.6, size: 'mid', areaLevels: T, circles: [[38.9090, 1.4330, 8000], [38.9800, 1.3030, 3000]] },
  { id: 'mallorca', name: 'Mallorca', country: 'Spain', region: 'Europe', tz: 'Europe/Madrid', currency: 'EUR', cost: 1.2, size: 'mid', areaLevels: T, circles: [[39.5700, 2.6500, 5000], [39.5100, 2.5350, 2000], [39.7670, 2.7150, 1500], [39.7480, 2.6490, 1000]] },
  { id: 'tenerife', name: 'Tenerife', country: 'Spain', region: 'Europe', tz: 'Atlantic/Canary', currency: 'EUR', cost: 0.95, size: 'mid', areaLevels: T, circles: [[28.4660, -16.2520, 3000], [28.4880, -16.3150, 2000], [28.0700, -16.7300, 4000], [28.4140, -16.5480, 1800]] },
  { id: 'costa-brava', name: 'Costa Brava', country: 'Spain', region: 'Europe', tz: 'Europe/Madrid', currency: 'EUR', cost: 1.1, size: 'small', areaLevels: T, circles: [[41.7200, 2.9320, 1500], [41.6990, 2.8460, 2000], [41.8880, 3.1830, 2500], [42.2880, 3.2770, 1500], [41.9540, 3.2080, 2000], [41.8170, 3.0670, 2000]] },
  { id: 'rome', name: 'Rome', country: 'Italy', region: 'Europe', tz: 'Europe/Rome', currency: 'EUR', cost: 1.05, size: 'big', areaLevels: N, circles: [[41.8970, 12.4790, 4800]] },
  { id: 'florence', name: 'Florence', country: 'Italy', region: 'Europe', tz: 'Europe/Rome', currency: 'EUR', cost: 1.1, size: 'mid', areaLevels: N, circles: [[43.7710, 11.2540, 3200]] },
  { id: 'milan', name: 'Milan', country: 'Italy', region: 'Europe', tz: 'Europe/Rome', currency: 'EUR', cost: 1.25, size: 'big', areaLevels: N, circles: [[45.4640, 9.1900, 5000]] },
  { id: 'bologna', name: 'Bologna', country: 'Italy', region: 'Europe', tz: 'Europe/Rome', currency: 'EUR', cost: 0.95, size: 'mid', areaLevels: N, circles: [[44.4940, 11.3430, 2800]] },
  { id: 'venice', name: 'Venice', country: 'Italy', region: 'Europe', tz: 'Europe/Rome', currency: 'EUR', cost: 1.35, size: 'mid', areaLevels: T, circles: [[45.4380, 12.3330, 3000], [45.4130, 12.3700, 1500]] },
  { id: 'verona', name: 'Verona', country: 'Italy', region: 'Europe', tz: 'Europe/Rome', currency: 'EUR', cost: 1.0, size: 'small', areaLevels: N, circles: [[45.4400, 10.9920, 2600]] },
  { id: 'parma', name: 'Parma', country: 'Italy', region: 'Europe', tz: 'Europe/Rome', currency: 'EUR', cost: 0.95, size: 'small', areaLevels: N, circles: [[44.8010, 10.3280, 2600]] },
  { id: 'amalfi', name: 'Amalfi Coast', country: 'Italy', region: 'Europe', tz: 'Europe/Rome', currency: 'EUR', cost: 1.45, size: 'small', areaLevels: T, circles: [[40.6280, 14.4840, 1500], [40.6340, 14.6020, 1500], [40.6490, 14.6110, 1000], [40.6260, 14.3760, 2000], [40.6120, 14.5300, 1000]] },
  { id: 'cinque-terre', name: 'Cinque Terre', country: 'Italy', region: 'Europe', tz: 'Europe/Rome', currency: 'EUR', cost: 1.3, size: 'small', areaLevels: T, circles: [[44.1350, 9.6840, 900], [44.1460, 9.6540, 1200], [44.1196, 9.7120, 900], [44.1070, 9.7290, 900], [44.0995, 9.7380, 1000], [44.1070, 9.8280, 2500]] },
  { id: 'dolomites', name: 'Dolomites', country: 'Italy', region: 'Europe', tz: 'Europe/Rome', currency: 'EUR', cost: 1.3, size: 'small', areaLevels: T, circles: [[46.5405, 12.1357, 4000], [46.5760, 11.6720, 2500], [46.4983, 11.3548, 2500], [46.5500, 11.8740, 3000]] },
  { id: 'tuscany', name: 'Tuscany', country: 'Italy', region: 'Europe', tz: 'Europe/Rome', currency: 'EUR', cost: 1.05, size: 'mid', areaLevels: T, circles: [[43.3188, 11.3308, 2500], [43.8430, 10.5050, 2000], [43.7160, 10.4000, 2500], [43.4677, 11.0432, 1200], [43.0920, 11.7800, 1200], [43.5850, 11.3170, 1500]] },
  { id: 'sicily', name: 'Sicily', country: 'Italy', region: 'Europe', tz: 'Europe/Rome', currency: 'EUR', cost: 0.9, size: 'mid', areaLevels: T, circles: [[38.1157, 13.3615, 4000], [37.5030, 15.0870, 3500], [37.8516, 15.2853, 1500], [37.0600, 15.2930, 2000], [38.0390, 14.0230, 1200]] },
  { id: 'sardinia', name: 'Sardinia', country: 'Italy', region: 'Europe', tz: 'Europe/Rome', currency: 'EUR', cost: 1.05, size: 'mid', areaLevels: T, circles: [[39.2170, 9.1130, 4200], [40.5580, 8.3190, 2000], [41.1360, 9.5350, 2500], [40.9230, 9.4980, 2000]] },
  { id: 'berlin', name: 'Berlin', country: 'Germany', region: 'Europe', tz: 'Europe/Berlin', currency: 'EUR', cost: 1.05, size: 'big', areaLevels: N, circles: [[52.5150, 13.4100, 6000]] },
  { id: 'munich', name: 'Munich', country: 'Germany', region: 'Europe', tz: 'Europe/Berlin', currency: 'EUR', cost: 1.3, size: 'big', areaLevels: N, circles: [[48.1370, 11.5750, 4500]] },
  { id: 'amsterdam', name: 'Amsterdam', country: 'Netherlands', region: 'Europe', tz: 'Europe/Amsterdam', currency: 'EUR', cost: 1.35, size: 'big', areaLevels: N, circles: [[52.3700, 4.8950, 4500]] },
  { id: 'brussels', name: 'Brussels', country: 'Belgium', region: 'Europe', tz: 'Europe/Brussels', currency: 'EUR', cost: 1.15, size: 'mid', areaLevels: N, circles: [[50.8460, 4.3520, 3500]] },
  { id: 'dublin', name: 'Dublin', country: 'Ireland', region: 'Europe', tz: 'Europe/Dublin', currency: 'EUR', cost: 1.35, size: 'big', areaLevels: N, circles: [[53.3450, -6.2650, 3800]] },
  { id: 'edinburgh', name: 'Edinburgh', country: 'United Kingdom', region: 'Europe', tz: 'Europe/London', currency: 'GBP', cost: 1.25, size: 'mid', areaLevels: N, circles: [[55.9520, -3.1900, 3200]] },
  { id: 'lisbon', name: 'Lisbon', country: 'Portugal', region: 'Europe', tz: 'Europe/Lisbon', currency: 'EUR', cost: 0.9, size: 'big', areaLevels: N,
    // its mapped neighbourhoods are mostly the parishes abolished in 2012 (Encarnação, Mártires, Socorro), which
    // crowd out the names students use; those are named here, from OSM's own nodes where they're well placed
    areaPoints: [['Bairro Alto', 38.7138, -9.1448], ['Chiado', 38.7106, -9.1412], ['Baixa', 38.7100, -9.1372], ['Príncipe Real', 38.7167, -9.1486], ['Intendente', 38.7213, -9.1360], ['Arroios', 38.73223, -9.13655], ['Alcântara', 38.70388, -9.18239], ['Belém', 38.69777, -9.20943]],
    areaRename: {
      'Santa Justa': 'Rossio', 'Santa Catarina': 'Bica', 'Santos-o-Velho': 'Santos', 'Santo Condestável': 'Campo de Ourique', 'São José': 'Avenida da Liberdade',
      'Coração de Jesus': 'Marquês de Pombal', 'São Sebastião da Pedreira': 'Avenidas Novas', 'São Vicente de Fora': 'São Vicente', 'São João': 'Penha de França', 'Almada Velha': 'Almada', 'Bairro dos Alfinetes': 'Marvila',
      // covered by the names above, or too small to be a neighbourhood (Lisbon's Castelo also shares its name with one in Almada)
      'Encarnação': null, 'Mártires': null, 'Sacramento': null, Chiado: null, 'Santa Maria Maior': null, 'São Nicolau': null, 'Socorro': null, 'São Cristóvão e São Lourenço': null,
      Castelo: null, Santiago: null, 'São Miguel': null, 'Mercês': null, 'São Mamede': null, 'Santo António': null, 'São Paulo': null, Restelo: null, 'Santo Amaro': null,
      'Santa Isabel': null, Prazeres: null, Pena: null, 'Santa Engrácia': null,
      'Casal Ventoso': null, 'Ceuta Sul': null, 'Quinta do Cabrinha': null, 'Quinta do Loureiro': null, 'Quinta da Alegria': null, 'Olho de Boi': null, Torcatas: null, Margueira: null, Arialva: null, 'Cristo-Rei': null,
    },
    circles: [[38.7130, -9.1400, 4000], [38.6970, -9.2060, 1500]] },
  { id: 'porto', name: 'Porto', country: 'Portugal', region: 'Europe', tz: 'Europe/Lisbon', currency: 'EUR', cost: 0.8, size: 'mid', areaLevels: N, circles: [[41.1470, -8.6120, 3500], [41.1820, -8.6890, 1500]] },
  { id: 'prague', name: 'Prague', country: 'Czechia', region: 'Europe', tz: 'Europe/Prague', currency: 'CZK', cost: 0.75, size: 'big', areaLevels: N, circles: [[50.0850, 14.4250, 3800]] },
  { id: 'vienna', name: 'Vienna', country: 'Austria', region: 'Europe', tz: 'Europe/Vienna', currency: 'EUR', cost: 1.15, size: 'big', areaLevels: N, circles: [[48.2085, 16.3720, 4000]] },
  { id: 'budapest', name: 'Budapest', country: 'Hungary', region: 'Europe', tz: 'Europe/Budapest', currency: 'HUF', cost: 0.65, size: 'big', areaLevels: N, circles: [[47.4980, 19.0550, 3600]] },
  { id: 'krakow', name: 'Kraków', country: 'Poland', region: 'Europe', tz: 'Europe/Warsaw', currency: 'PLN', cost: 0.6, size: 'mid', areaLevels: N, circles: [[50.0590, 19.9400, 3000]] },
  { id: 'warsaw', name: 'Warsaw', country: 'Poland', region: 'Europe', tz: 'Europe/Warsaw', currency: 'PLN', cost: 0.7, size: 'big', areaLevels: N, circles: [[52.2300, 21.0110, 4200]] },
  { id: 'copenhagen', name: 'Copenhagen', country: 'Denmark', region: 'Europe', tz: 'Europe/Copenhagen', currency: 'DKK', cost: 1.55, size: 'big', areaLevels: N, circles: [[55.6790, 12.5800, 4000]] },
  { id: 'stockholm', name: 'Stockholm', country: 'Sweden', region: 'Europe', tz: 'Europe/Stockholm', currency: 'SEK', cost: 1.35, size: 'big', areaLevels: N, circles: [[59.3300, 18.0680, 4000]] },
  { id: 'athens', name: 'Athens', country: 'Greece', region: 'Europe', tz: 'Europe/Athens', currency: 'EUR', cost: 0.8, size: 'big', areaLevels: N, circles: [[37.9760, 23.7300, 3600]] },
  { id: 'greek-islands', name: 'Greek Islands', country: 'Greece', region: 'Europe', tz: 'Europe/Athens', currency: 'EUR', cost: 1.25, size: 'mid', areaLevels: T, circles: [[36.4170, 25.4320, 2500], [36.4610, 25.3760, 1500], [37.1240, 25.2370, 1500], [37.0850, 25.1500, 1500], [37.1050, 25.3760, 2000], [36.7230, 25.2820, 1500], [36.7260, 24.4460, 1500]] },
  { id: 'mykonos', name: 'Mykonos', country: 'Greece', region: 'Europe', tz: 'Europe/Athens', currency: 'EUR', cost: 1.7, size: 'small', areaLevels: T, circles: [[37.4460, 25.3290, 3000], [37.4130, 25.3550, 2500], [37.4230, 25.3240, 1500]] },
  { id: 'dubrovnik', name: 'Dubrovnik', country: 'Croatia', region: 'Europe', tz: 'Europe/Zagreb', currency: 'EUR', cost: 1.25, size: 'small', areaLevels: T, circles: [[42.6480, 18.0880, 3500]] },
  { id: 'hvar', name: 'Hvar', country: 'Croatia', region: 'Europe', tz: 'Europe/Zagreb', currency: 'EUR', cost: 1.3, size: 'small', areaLevels: T, circles: [[43.1720, 16.4420, 2500], [43.1830, 16.5960, 1500]] },
  { id: 'malta', name: 'Malta', country: 'Malta', region: 'Europe', tz: 'Europe/Malta', currency: 'EUR', cost: 0.95, size: 'mid', areaLevels: T, areaNamesEn: true,
    // Valletta itself has no mapped centre, only its districts
    areaRename: { 'Il-Mandraġġ': 'Valletta', 'Il-Baviera': 'Valletta', "L-Arċipierku": 'Valletta', Camarata: 'Valletta' }, circles: [[35.8990, 14.5140, 2000], [35.9200, 14.4890, 1500], [35.9120, 14.5040, 1200], [35.8860, 14.4030, 800]] },
  { id: 'iceland', name: 'Iceland', country: 'Iceland', region: 'Europe', tz: 'Atlantic/Reykjavik', currency: 'ISK', cost: 1.8, size: 'mid', areaLevels: N, circles: [[64.1466, -21.9426, 3500]] },
  { id: 'tromso', name: 'Tromsø', country: 'Norway', region: 'Europe', tz: 'Europe/Oslo', currency: 'NOK', cost: 1.7, size: 'small', areaLevels: N, areaRename: { 'Tromsdalen - Romssavággi': 'Tromsdalen' }, circles: [[69.6496, 18.9560, 3000]] },
  { id: 'interlaken', name: 'Interlaken', country: 'Switzerland', region: 'Europe', tz: 'Europe/Zurich', currency: 'CHF', cost: 1.75, size: 'small', areaLevels: T, areaRename: { 'Ringgenberg BE': 'Ringgenberg' }, circles: [[46.6860, 7.8630, 3000], [46.6240, 8.0410, 1500], [46.5930, 7.9080, 1200]] },
  { id: 'zermatt', name: 'Zermatt', country: 'Switzerland', region: 'Europe', tz: 'Europe/Zurich', currency: 'CHF', cost: 1.95, size: 'small', areaLevels: T, circles: [[46.0207, 7.7491, 2500]] },
  { id: 'chamonix', name: 'Chamonix', country: 'France', region: 'Europe', tz: 'Europe/Paris', currency: 'EUR', cost: 1.35, size: 'small', areaLevels: T, circles: [[45.9237, 6.8694, 3000]] },
  { id: 'lucerne', name: 'Lucerne', country: 'Switzerland', region: 'Europe', tz: 'Europe/Zurich', currency: 'CHF', cost: 1.7, size: 'small', areaLevels: N, circles: [[47.0502, 8.3093, 2600]] },
  { id: 'south-of-france', name: 'South of France', country: 'France', region: 'Europe', tz: 'Europe/Paris', currency: 'EUR', cost: 1.45, size: 'mid', areaLevels: T, areaRename: { 'Vieille Ville': 'Vieil Antibes', 'Centre Ville': 'Antibes centre' }, circles: [[43.6990, 7.2700, 3500], [43.5510, 7.0130, 2000], [43.5800, 7.1250, 2000], [43.2700, 6.6400, 2000], [43.7384, 7.4246, 2000]] },
  { id: 'albania', name: 'Albania', country: 'Albania', region: 'Europe', tz: 'Europe/Tirane', currency: 'ALL', cost: 0.5, size: 'mid', areaLevels: T, circles: [[41.3275, 19.8187, 3500], [39.8750, 20.0050, 2500], [39.7680, 20.0000, 1500], [40.1530, 19.6380, 2000], [40.7050, 19.9520, 1500]] },

  // ── Beyond Europe ─────────────────────────────────────────────────────────
  { id: 'morocco', name: 'Morocco', country: 'Morocco', region: 'Beyond Europe', tz: 'Africa/Casablanca', currency: 'MAD', cost: 0.45, size: 'mid', areaLevels: T, areaRename: { Medina: 'Marrakech Medina', 'Al-Qaṣba': 'Essaouira Kasbah', 'Ahl Akādīr': 'Essaouira Medina' }, circles: [[31.6300, -7.9900, 4000], [31.5130, -9.7700, 2000], [34.0640, -4.9750, 2500], [35.1710, -5.2690, 1200], [30.5450, -9.7090, 1500]] },
  { id: 'tel-aviv', name: 'Tel Aviv', country: 'Israel', region: 'Beyond Europe', tz: 'Asia/Jerusalem', currency: 'ILS', cost: 1.4, size: 'big', areaLevels: N, circles: [[32.0750, 34.7750, 4000]] },
  { id: 'cape-town', name: 'Cape Town', country: 'South Africa', region: 'Beyond Europe', tz: 'Africa/Johannesburg', currency: 'ZAR', cost: 0.55, size: 'big', areaLevels: N, areaRename: { Waterfront: 'V&A Waterfront', "Deuvil's Peak Estate": "Devil's Peak Estate" }, circles: [[-33.9200, 18.4200, 4500], [-33.9510, 18.3780, 1500]] },
  { id: 'tokyo', name: 'Tokyo', country: 'Japan', region: 'Beyond Europe', tz: 'Asia/Tokyo', currency: 'JPY', cost: 1.0, size: 'big', areaLevels: N, circles: [[35.6595, 139.7005, 2600], [35.6938, 139.7034, 2200], [35.6628, 139.7314, 1400], [35.6614, 139.6680, 1000], [35.6717, 139.7650, 1800], [35.7148, 139.7967, 1400], [35.7050, 139.6490, 800]] },
  { id: 'kyoto', name: 'Kyoto', country: 'Japan', region: 'Beyond Europe', tz: 'Asia/Tokyo', currency: 'JPY', cost: 0.9, size: 'mid', areaLevels: [],
    // its mapped neighbourhoods are 2,300 street blocks ("Nijuikkencho"), so it names its own
    areaPoints: [['Gion', 35.0037, 135.7751], ['Pontochō', 35.0060, 135.7710], ['Kawaramachi', 35.0040, 135.7685], ['Nishiki', 35.0050, 135.7646], ['Karasuma', 35.0037, 135.7595], ['Sanjō', 35.0090, 135.7720], ['Kyoto Station', 34.9858, 135.7588], ['Higashiyama', 34.9965, 135.7810], ['Okazaki', 35.0130, 135.7830], ['Demachiyanagi', 35.0300, 135.7720], ['Ginkakuji', 35.0270, 135.7940], ['Nijō', 35.0142, 135.7482], ['Arashiyama', 35.0127, 135.6777], ['Fushimi Inari', 34.9671, 135.7727]], circles: [[35.0040, 135.7680, 3500], [35.0094, 135.6668, 1500], [34.9671, 135.7727, 800]] },
  { id: 'thailand', name: 'Thailand', country: 'Thailand', region: 'Beyond Europe', tz: 'Asia/Bangkok', currency: 'THB', cost: 0.45, size: 'big', areaLevels: T,
    // Chiang Mai has one mapped community, and Bangkok lacks names visitors use
    areaPoints: [['Old City', 18.7880, 98.9880], ['Tha Phae Gate', 18.7877, 98.9935], ['Nimman', 18.7990, 98.9680], ['Night Bazaar', 18.7868, 99.0003], ['Santitham', 18.8020, 98.9800], ['Khao San', 13.7590, 100.4975], ['Thonglor', 13.7320, 100.5830], ['Ari', 13.7795, 100.5445]],
    areaRename: { 'Pa Tong': 'Patong', 'Ban Ao Nang': 'Ao Nang', 'Ban Haad Rin': 'Haad Rin', 'Ban Hat Sai Ri': 'Sairee', 'Bangkok Boyz Town': null }, circles: [[13.7420, 100.5400, 5000], [18.7880, 98.9850, 2500], [18.7990, 98.9680, 1000], [7.8960, 98.2960, 2000], [9.6760, 100.0650, 1500], [10.0990, 99.8270, 1500], [8.0330, 98.8230, 1500]] },
  { id: 'bali', name: 'Bali', country: 'Indonesia', region: 'Beyond Europe', tz: 'Asia/Makassar', currency: 'IDR', cost: 0.45, size: 'mid', areaLevels: T, circles: [[-8.6500, 115.1380, 3000], [-8.6900, 115.1630, 2500], [-8.5069, 115.2625, 2500], [-8.8150, 115.0900, 4000]] },
  { id: 'sydney', name: 'Sydney', country: 'Australia', region: 'Beyond Europe', tz: 'Australia/Sydney', currency: 'AUD', cost: 1.3, size: 'big', areaLevels: N, circles: [[-33.8700, 151.2090, 4500], [-33.8910, 151.2740, 1500], [-33.7970, 151.2850, 1200]] },
  { id: 'melbourne', name: 'Melbourne', country: 'Australia', region: 'Beyond Europe', tz: 'Australia/Melbourne', currency: 'AUD', cost: 1.25, size: 'big', areaLevels: N, areaRename: { Melbourne: 'Melbourne CBD', 'Little Italy': 'Carlton' }, circles: [[-37.8136, 144.9631, 4000], [-37.8670, 144.9800, 1500]] },
  { id: 'perth', name: 'Perth', country: 'Australia', region: 'Beyond Europe', tz: 'Australia/Perth', currency: 'AUD', cost: 1.2, size: 'mid', areaLevels: T,
    // the city centre has no mapped neighbourhood, so its shops and bars took the Cultural Centre's name
    areaPoints: [['Perth CBD', -31.9545, 115.8590]], circles: [[-31.9530, 115.8570, 3500], [-32.0560, 115.7480, 1500], [-31.9960, 115.7560, 1000]] },
  { id: 'byron-bay', name: 'Byron Bay', country: 'Australia', region: 'Beyond Europe', tz: 'Australia/Sydney', currency: 'AUD', cost: 1.3, size: 'small', areaLevels: T, circles: [[-28.6430, 153.6120, 3500]] },
  { id: 'cairns', name: 'Cairns', country: 'Australia', region: 'Beyond Europe', tz: 'Australia/Brisbane', currency: 'AUD', cost: 1.1, size: 'small', areaLevels: T, circles: [[-16.9200, 145.7760, 3000], [-16.7450, 145.6700, 1200]] },
  { id: 'queenstown', name: 'Queenstown', country: 'New Zealand', region: 'Beyond Europe', tz: 'Pacific/Auckland', currency: 'NZD', cost: 1.2, size: 'small', areaLevels: T, circles: [[-45.0312, 168.6626, 3000], [-44.9420, 168.8330, 1000], [-44.7000, 169.1350, 1500]] },
];

// Approximate reference rates: units of each currency per 1 euro. These are rounded
// reference figures, labelled in the app as approximate, and the user can set their own.
export const FX_PER_EUR = {
  EUR: 1, GBP: 0.86, USD: 1.16, CAD: 1.62, AUD: 1.77, NZD: 2.0, CHF: 0.94, JPY: 175,
  CNY: 8.3, KRW: 1650, SGD: 1.5, HKD: 9.0, INR: 101, MXN: 21.5, BRL: 6.3, SEK: 11.0,
  NOK: 11.7, DKK: 7.46, ISK: 144, CZK: 24.4, HUF: 390, PLN: 4.25, MAD: 10.7, ILS: 3.9,
  ZAR: 20.3, THB: 37.5, IDR: 19000, ALL: 97,
};
export const FX_DATE = '2026-11';
