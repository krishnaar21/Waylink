// Renders the web app's icon SVGs (web-v0/img/logos) as full-bleed 1024 px PNG app icons for iOS.
// iOS rounds the corners itself, so each SVG's rounded backing square is drawn square.
// Run from the repo root: node ios/tools/app_icons.js
const fs = require('fs'), path = require('path');
const { chromium } = require('playwright');
const ROOT = path.resolve(__dirname, '../..');
const LOGOS = path.join(ROOT, 'web-v0/img/logos');
const OUT = path.join(ROOT, 'ios/Waylink/Assets.xcassets');
const STYLES = { chrome: 'wl-icon-chrome', retro: 'wl-icon-retro', leather: 'wl-icon-leather', ascii: 'wl-icon-ascii', wool: 'wl-icon-wool', oil: 'wl-icon-oil', stitch: 'wl-icon-stitch' };
for (const a of ['rust', 'wine', 'blue', 'slate', 'amber', 'mint']) STYLES['classic_' + a] = 'wl-loop-' + a;
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1024, height: 1024 }, deviceScaleFactor: 1 });
  for (const [key, file] of Object.entries(STYLES)) {
    let svg = fs.readFileSync(path.join(LOGOS, file + '.svg'), 'utf8');
    svg = svg.replace(/(<rect[^>]*?)\s+rx="[^"]*"/, '$1');
    await p.setContent(`<html><body style="margin:0;background:#000">${svg.replace('<svg ', '<svg width="1024" height="1024" ')}</body></html>`);
    const png = await p.screenshot({ clip: { x: 0, y: 0, width: 1024, height: 1024 } });
    // The default icon (classic wine) is AppIcon; the others are alternates.
    const name = key === 'classic_wine' ? 'AppIcon' : 'AppIcon-' + key;
    const dir = path.join(OUT, name + '.appiconset');
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, 'icon.png'), png);
    fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({ images: [{ filename: 'icon.png', idiom: 'universal', platform: 'ios', size: '1024x1024' }], info: { author: 'xcode', version: 1 } }, null, 2));
    // A small preview the Settings picker can show (app icons themselves can't be loaded as images).
    const pdir = path.join(OUT, 'Art', 'appicon_' + key + '.imageset');
    fs.mkdirSync(pdir, { recursive: true });
    await p.setViewportSize({ width: 168, height: 168 });
    await p.setContent(`<html><body style="margin:0;background:transparent">${fs.readFileSync(path.join(LOGOS, file + '.svg'), 'utf8').replace('<svg ', '<svg width="168" height="168" ')}</body></html>`);
    fs.writeFileSync(path.join(pdir, 'appicon_' + key + '.png'), await p.screenshot({ omitBackground: true, clip: { x: 0, y: 0, width: 168, height: 168 } }));
    fs.writeFileSync(path.join(pdir, 'Contents.json'), JSON.stringify({ images: [{ filename: 'appicon_' + key + '.png', idiom: 'universal', scale: '3x' }], info: { author: 'xcode', version: 1 } }, null, 2));
    await p.setViewportSize({ width: 1024, height: 1024 });
  }
  await b.close();
  console.log(Object.keys(STYLES).length + ' icons');
})();
