// Draws every Waylink app icon and writes it for iOS, Android and the web favicon.
// The W is a rounded tube: light from the upper left, a soft highlight along it, a shadow on the tile.
// Run from the repo root: node tools/app_icons.mjs   (needs Playwright's Chromium and Python Pillow)
// web-v0 is only read (the ASCII letters and the cross stitches), never written.
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
const { chromium } = createRequire(import.meta.url)('playwright');

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const v0 = (f) => fs.readFileSync(path.join(ROOT, 'web-v0/img/logos', f), 'utf8');
const D = 'M2.5 44C3 64 12 80 25 80C37 80 42 64 46 50C48.8 40.5 54.5 31 54 22C53.6 13.5 39 12.5 38.6 22C38.2 31 43.4 40.5 46.8 50C51 64 58 80 71 80C84 80 90 56 91.5 26L91.5 14';
const POLY = '-20,-20 6,-20 6,44 3.8,48.5 2.1,52.5 0.9,56 0.2,59 -0.1,61.5 -20,61.5';
const T = 'translate(256 262) scale(3.6) translate(-47 -48)';

// Tiles reach past 0..512, so Android's larger adaptive layer is covered edge to edge.
const FULL = 'x="-256" y="-256" width="1024" height="1024"';
const tile = (fill, x = '') => `<rect ${FULL} fill="${fill}" ${x}/>`;
const stops = (l) => l.map(([o, c]) => `<stop offset="${o}" stop-color="${c}"/>`).join('');
const lin = (id, l, x1 = 0, y1 = 0, x2 = 0, y2 = 512) => `<linearGradient id="${id}" gradientUnits="userSpaceOnUse" x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}">${stops(l)}</linearGradient>`;
const rad = (id, l, cx, cy, r) => `<radialGradient id="${id}" gradientUnits="userSpaceOnUse" cx="${cx}" cy="${cy}" r="${r}">${stops(l)}</radialGradient>`;

// The ASCII letters and the stitches were drawn on a slightly smaller W.
const T2 = 'translate(256 266) scale(3.5) translate(-47 -48)';

const line = (stroke, w = 11, x = '', t = T) => `<g mask="url(#${t === T ? 'tp' : 'tp2'})"><path transform="${t}" d="${D}" fill="none" stroke="${stroke}" stroke-width="${w}" stroke-linejoin="round" ${x}/></g>`;

const taper = (id, t) => `<mask id="${id}" maskUnits="userSpaceOnUse" ${FULL}><rect ${FULL} fill="#fff"/><g transform="${t}"><polygon points="${POLY}" fill="#000"/></g></mask>`;
/** A rounded outline around the W, so the tapered start keeps its shape. */
const outline = (color, s) => `<defs><filter id="grow" filterUnits="userSpaceOnUse" ${FULL}><feGaussianBlur in="SourceAlpha" stdDeviation="${s}"/><feComponentTransfer result="a"><feFuncA type="linear" slope="14" intercept="-1.2"/></feComponentTransfer><feFlood flood-color="${color}"/><feComposite in2="a" operator="in"/></filter></defs><g filter="url(#grow)">${line('#000')}</g>`;

const ridge = (stroke, w, t, dx, dy) => `<path transform="translate(${dx} ${dy}) ${t}" d="${D}" fill="none" stroke="${stroke}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"/>`;
const blur = (id, s) => `<filter id="${id}" filterUnits="userSpaceOnUse" ${FULL}><feGaussianBlur stdDeviation="${s}"/></filter>`;

/**
 * Turns a drawn W into a lit tube. A soft ridge of light runs along the stroke, shifted to the upper left,
 * the far side falls into `lo`, and a shadow lands on the tile. n keeps ids apart when an icon has two tubes.
 */
const round = ({ hi, hiA = 0.5, lo = '#000', loA = 0, sh, shA = 0.4, w = 11, t = T, n = '' }, body) => {
  const k = w / 11, dx = -7.2 * k, dy = -9.4 * k;
  return `<defs>${blur('hb' + n, 6.2 * k)}
<filter id="s${n}" filterUnits="userSpaceOnUse" ${FULL} color-interpolation-filters="sRGB"><feGaussianBlur in="SourceAlpha" stdDeviation="9"/><feOffset dx="1" dy="9" result="o"/><feFlood flood-color="${sh}" flood-opacity="${shA}"/><feComposite in2="o" operator="in"/><feMerge><feMergeNode/><feMergeNode in="SourceGraphic"/></feMerge></filter>
<mask id="m${n}" maskUnits="userSpaceOnUse" ${FULL} style="mask-type:alpha">${body}</mask>
${loA ? `<mask id="d${n}" maskUnits="userSpaceOnUse" ${FULL}><rect ${FULL} fill="#fff"/><g filter="url(#hb${n})">${ridge('#000', 6.5 * k, t, dx, dy)}</g></mask>` : ''}</defs>
<g filter="url(#s${n})">${body}</g><g mask="url(#m${n})">${loA ? `<rect ${FULL} fill="${lo}" opacity="${loA}" mask="url(#d${n})"/>` : ''}<g filter="url(#hb${n})" opacity="${hiA}">${ridge(hi, 4.6 * k, t, dx, dy)}</g></g>`;
};

// Classic, one per accent: [tile top, tile middle, tile bottom, tube, highlight, shadow]
const CLASSIC = {
  wine: ['#FFFDFD', '#F5E9EC', '#E5C8CE', '#6F2428', '#BDD1CC', '#4A1A1E'],
  rust: ['#FFFDFC', '#F8EAE5', '#EBCBC1', '#8A3820', '#EBD6C8', '#54200F'],
  blue: ['#FDFEFF', '#E8EEFA', '#C6D4F0', '#1F4287', '#CBDCF2', '#10264F'],
  slate: ['#FEFEFF', '#EDEFF2', '#CDD3DB', '#3A424E', '#D6DAD9', '#1C222B'],
  amber: ['#FFFEFB', '#F9F0DF', '#ECD7B0', '#855612', '#F3E2BC', '#4E3208'],
  mint: ['#FCFFFE', '#E6F3EF', '#C0DDD4', '#1D5A49', '#CBE8DE', '#0E3329'],
};
const classic = ([a, b, c, tubeC, hi, sh]) => `<defs>${lin('bg', [[0, b], [0.35, b], [1, c]], 236, 0, 276, 512)}<radialGradient id="lt" gradientUnits="userSpaceOnUse" cx="130" cy="50" r="420"><stop offset="0" stop-color="${a}"/><stop offset=".35" stop-color="${a}" stop-opacity=".85"/><stop offset="1" stop-color="${a}" stop-opacity="0"/></radialGradient></defs>${tile('url(#bg)')}${tile('url(#lt)')}${round({ hi, sh }, line(tubeC))}`;

const frameless = (s) => s.match(/<path d="[^"]+" stroke="#1E1F22"[^>]*\/>/)[0];
const ART = {
  chrome: () => `<defs>${lin('bg', [[0, '#F1F3F6'], [0.5, '#A6ADB7'], [0.52, '#BCC2CA'], [1, '#757C86']])}${lin('g', [[0, '#F4F6F8'], [0.42, '#C3C9D1'], [0.56, '#7C838E'], [0.72, '#B9C0C9'], [1, '#E3E7EB']], 40, 12, 52, 86)}
<filter id="br" filterUnits="userSpaceOnUse" ${FULL}><feTurbulence type="fractalNoise" baseFrequency=".9 .012" numOctaves="2" seed="4"/><feColorMatrix values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  0 0 0 .18 0"/></filter>
${rad('rv', [[0, '#C9CED5'], [0.5, '#7E858F'], [1, '#4B5058']], 0, 0, 13)}</defs>${tile('url(#bg)')}${tile('#fff', 'filter="url(#br)"')}
${[[74, 74], [438, 74], [74, 438], [438, 438]].map(([x, y]) => `<g transform="translate(${x} ${y})"><circle cy="2.5" r="12" fill="#2B2F35" opacity=".35"/><circle r="11" fill="url(#rv)"/></g>`).join('')}
${outline('#30353D', 3)}
${round({ hi: '#FFFFFF', hiA: 0.7, lo: '#1D2026', loA: 0.7, sh: '#14171C', shA: 0.55 }, line('url(#g)'))}`,
  retro: () => `<defs>${lin('bg', [[0, '#FBF2DC'], [1, '#EBD9B2']])}</defs>${tile('url(#bg)')}
<rect x="-256" y="330" width="1024" height="34" fill="#E8A13A"/><rect x="-256" y="372" width="1024" height="34" fill="#D9672B"/><rect x="-256" y="414" width="1024" height="34" fill="#A8322A"/>
${round({ hi: '#E9D9C4', hiA: 0.5, sh: '#2A160A', shA: 0.45 }, outline('#3A2A1E', 5))}
${round({ hi: '#FFFFFF', hiA: 0.8, lo: '#7A4E22', loA: 0.55, sh: '#000', shA: 0, w: 5, n: '2' }, line('#F0DFBC', 5))}`,
  leather: () => `<defs>${lin('bg', [[0, '#96552D'], [1, '#532711']])}<filter id="lt" filterUnits="userSpaceOnUse" ${FULL}><feTurbulence type="fractalNoise" baseFrequency=".55" numOctaves="3" seed="7"/><feColorMatrix values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 .35 0"/></filter></defs>${tile('url(#bg)')}${tile('#000', 'filter="url(#lt)"')}
<g fill="none" stroke-width="5" stroke-dasharray="14 10" stroke-linecap="round"><rect x="40" y="43" width="432" height="432" rx="88" stroke="#1F0D04" opacity=".55"/><rect x="40" y="40" width="432" height="432" rx="88" stroke="#E7C79A"/></g>
${round({ hi: '#FFFBEF', hiA: 0.6, lo: '#6E3B14', loA: 0.7, sh: '#1A0A02', shA: 0.7 }, line('#DDB780'))}`,
  ascii: () => {
    const s = v0('wl-icon-ascii.svg');
    const text = s.match(/<g font-family[\s\S]*?<\/g>/)[0].replace(/<text[^>]*>\$ waylink<\/text>/, '');
    return `<defs>${rad('bg', [[0, '#1B3527'], [1, '#040806']], 215, 180, 400)}<pattern id="scan" width="6" height="6" patternUnits="userSpaceOnUse"><rect width="6" height="2" fill="#000" opacity=".3"/></pattern></defs>${tile('url(#bg)')}
<text x="64" y="102" font-family="Menlo, Consolas, monospace" font-size="28" fill="#7CF29A" opacity=".55">$ waylink</text>
${round({ hi: '#2F7A4B', hiA: 0.55, sh: '#000', shA: 0.75, t: T2 }, line('#0C2416', 13, '', T2))}
<defs>${blur('gl', 5)}
${blur('td', 7)}<mask id="lit" maskUnits="userSpaceOnUse" ${FULL}><g filter="url(#td)">${ridge('#fff', 6, T2, -6.5, -9)}</g></mask></defs>
<g opacity=".35" filter="url(#gl)">${text}</g><g opacity=".5">${text}</g><g mask="url(#lit)">${text.replace(/fill="#7CF29A"/, 'fill="#C9FFD8"')}</g>${tile('url(#scan)')}`;
  },
  wool: () => {
    const defs = v0('wl-icon-wool.svg').match(/<pattern id="knit"[\s\S]*?<\/pattern>\s*<pattern id="thread"[\s\S]*?<\/pattern>\s*<filter id="fz">[\s\S]*?<\/filter>/)[0];
    return `<defs>${defs}${rad('v', [[0, '#fff'], [1, '#000']], 190, 130, 470)}</defs>${tile('url(#knit)')}${tile('url(#v)', 'opacity=".3" style="mix-blend-mode:soft-light"')}
<rect x="40" y="40" width="432" height="432" rx="86" fill="none" stroke="#4A1A18" stroke-width="6" stroke-dasharray="2 6"/>
${round({ hi: '#FFFDF4', hiA: 0.5, lo: '#5B3412', loA: 0.5, sh: '#220605', shA: 0.7, t: T2 }, `<path transform="${T2}" d="${D}" fill="none" stroke="url(#thread)" stroke-width="11.5" stroke-linejoin="round" filter="url(#fz)"/>`)}`;
  },
  oil: () => `<defs>${rad('bg', [[0, '#343841'], [1, '#07080A']], 180, 150, 430)}${rad('pool', [[0, '#4A35A0'], [0.6, '#14424A'], [1, '#07080A']], 256, 330, 210)}${lin('g', [[0, '#7B4BFF'], [0.3, '#2BD3C4'], [0.55, '#E7D44A'], [0.8, '#FF4F9A'], [1, '#5B3BFF']], 0, 10, 100, 70)}${blur('soft', 24)}</defs>${tile('url(#bg)')}
<g filter="url(#soft)" opacity=".45" transform="translate(0 16)">${line('url(#g)')}</g>
${round({ hi: '#FFFFFF', hiA: 0.6, lo: '#120428', loA: 0.7, sh: '#000', shA: 0.8 }, line('url(#g)'))}`,
  stitch: () => `<defs>${lin('bg', [[0, '#FFFFFF'], [0.2, '#FFFFFF'], [1, '#DFDACD']], 190, 0, 300, 512)}
<pattern id="weave" width="11" height="11" patternUnits="userSpaceOnUse"><path d="M0 .5H11M.5 0V11" stroke="#8D846F" stroke-width="1" opacity=".16"/></pattern></defs>${tile('url(#bg)')}${tile('url(#weave)')}
<g transform="translate(5 0)">${round({ hi: '#FFFFFF', hiA: 0.95, lo: '#8F8573', loA: 0.6, sh: '#3A3324', shA: 0.45, t: T2 }, line('#E9E3D4', 14, '', T2))}</g>
<g transform="translate(.8 1.8)" opacity=".3">${frameless(v0('wl-icon-stitch.svg'))}</g>${frameless(v0('wl-icon-stitch.svg'))}`,
};
for (const [k, c] of Object.entries(CLASSIC)) ART['classic_' + k] = () => classic(c);

const svg = (body, { box = '0 0 512 512', size, clip } = {}) =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${box}"${size ? ` width="${size}" height="${size}"` : ''}><defs>${taper('tp', T)}${body.includes('#tp2') ? taper('tp2', T2) : ''}${clip ? '<clipPath id="tile"><rect width="512" height="512" rx="114"/></clipPath>' : ''}</defs>${clip ? `<g clip-path="url(#tile)">${body}</g>` : body}</svg>`;

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'wl-icons-'));
const XC = path.join(ROOT, 'ios/Waylink/Assets.xcassets');
const RES = path.join(ROOT, 'android/app/src/main/res/drawable-nodpi');
const json = (f, o) => fs.writeFileSync(f, JSON.stringify({ ...o, info: { author: 'xcode', version: 1 } }, null, 2));
// Android's adaptive layer is 108 dp; the tile takes 62 dp of it, so the W stays in the 66 dp safe circle.
const A = 512 * 108 / 62, ANDROID = `${256 - A / 2} ${256 - A / 2} ${A} ${A}`;
const webp = [];

const b = await chromium.launch();
const p = await b.newPage();
const shot = async (size, markup, file, alpha) => {
  await p.setViewportSize({ width: size, height: size });
  await p.setContent(`<body style="margin:0${alpha ? ';background:transparent' : ''}">${markup}</body>`);
  await p.screenshot({ path: file, omitBackground: !!alpha });
};
for (const [key, art] of Object.entries(ART)) {
  const body = art();
  // iOS rounds the corners itself. Classic wine is the default icon (AppIcon), the rest are alternates.
  const set = path.join(XC, (key === 'classic_wine' ? 'AppIcon' : 'AppIcon-' + key) + '.appiconset');
  fs.mkdirSync(set, { recursive: true });
  await shot(1024, svg(body, { size: 1024 }), path.join(set, 'icon.png'));
  json(path.join(set, 'Contents.json'), { images: [{ filename: 'icon.png', idiom: 'universal', platform: 'ios', size: '1024x1024' }] });
  // Settings picker preview: 64 pt at 3x.
  const prev = path.join(XC, 'Art', `appicon_${key}.imageset`);
  fs.mkdirSync(prev, { recursive: true });
  const png = path.join(prev, `appicon_${key}.png`);
  await shot(192, svg(body, { size: 192, clip: true }), png, true);
  json(path.join(prev, 'Contents.json'), { images: [{ filename: `appicon_${key}.png`, idiom: 'universal', scale: '3x' }] });
  webp.push([png, path.join(RES, `appicon_${key}.webp`)]);
  const layer = path.join(tmp, key + '.png');
  await shot(432, svg(body, { size: 432, box: ANDROID }), layer);
  webp.push([layer, path.join(RES, `ic_app_${key}.webp`)]);
  if (key.startsWith('classic_')) fs.writeFileSync(path.join(ROOT, 'web/img/logos', `wl-loop-${key.slice(8)}.svg`), svg(body, { clip: true }));
}
await b.close();
execFileSync('python3', ['-c', 'import sys,json\nfrom PIL import Image\nfor a,b in json.loads(sys.argv[1]): Image.open(a).save(b,"WEBP",quality=92,method=6)', JSON.stringify(webp)]);
fs.rmSync(tmp, { recursive: true });
console.log(Object.keys(ART).length + ' icons');
