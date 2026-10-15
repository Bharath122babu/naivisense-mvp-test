import wake from './wake.mjs';

export default async function handler(req, res) {
  let ready = false;
  const probe = {
    setHeader() {},
    status(code) { ready = code === 200; return this; },
    json() {},
    end() {},
  };
  await wake({ method: 'GET', headers: {} }, probe);
  if (!ready) return res.status(503).send('The test server is starting. Please retry shortly.');
  res.setHeader('Cache-Control', 'no-store');
  res.redirect(302, 'https://sb-7ocbi5at5sdk.vercel.run/downloads/NaiviSense.apk');
}
