// Writes the app URL into www/app-url.js, which the offline page uses to retry.
const fs = require('node:fs');
const path = require('node:path');

const raw = (process.env.NAIVISENSE_APP_URL || '').trim().replace(/\/+$/, '');
if (!/^https:\/\/[^/\s?#]+$/.test(raw)) {
  console.error('Set NAIVISENSE_APP_URL to the HTTPS origin of your Cloudflare Pages site, e.g. https://naivisense.pages.dev');
  process.exit(1);
}
const www = path.join(__dirname, '..', 'www');
fs.writeFileSync(path.join(www, 'app-url.js'), `window.NAIVISENSE_URL = ${JSON.stringify(raw)};\n`);

console.log('Prepared www for', raw);
