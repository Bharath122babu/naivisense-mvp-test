// Builds the source images for `capacitor-assets` from the app's brand logo (run: npm run assets).
const path = require('node:path');
const sharp = require('sharp');

const logo = path.join(__dirname, '..', '..', 'assets', 'brand', 'naivisense-logo.png');
const out = path.join(__dirname, '..', 'assets');
const BACKGROUND = '#F5F8FC';

async function roundedTile(size, radius) {
  const mask = Buffer.from(`<svg width="${size}" height="${size}"><rect width="${size}" height="${size}" rx="${radius}" ry="${radius}"/></svg>`);
  return sharp(logo).resize(size, size).composite([{ input: mask, blend: 'dest-in' }]).png().toBuffer();
}

(async () => {
  // Launcher icon: the logo as-is (adaptive icon uses it as the foreground on a light background).
  await sharp(logo).resize(1024, 1024).png().toFile(path.join(out, 'icon-only.png'));
  // Adaptive icons are masked to a circle/squircle, so keep the artwork inside the central safe zone.
  const art = await sharp(logo).resize(640, 640).png().toBuffer();
  await sharp({ create: { width: 1024, height: 1024, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } } })
    .composite([{ input: art, left: 192, top: 192 }]).png().toFile(path.join(out, 'icon-foreground.png'));
  await sharp({ create: { width: 1024, height: 1024, channels: 4, background: BACKGROUND } }).png().toFile(path.join(out, 'icon-background.png'));
  // Splash: the logo as a rounded tile centred on the app background colour.
  const size = 2732, tile = 820;
  await sharp({ create: { width: size, height: size, channels: 4, background: BACKGROUND } })
    .composite([{ input: await roundedTile(tile, 180), left: (size - tile) / 2, top: (size - tile) / 2 }])
    .png().toFile(path.join(out, 'splash.png'));
  console.log('Brand assets written to', out);
})();
