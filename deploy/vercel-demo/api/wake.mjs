import { Sandbox } from '@vercel/sandbox';

const origin = 'https://sb-7ocbi5at5sdk.vercel.run';
let pending;
let readyUntil = 0;

async function ensureReady() {
  if (Date.now() < readyUntil) return;
  if (!pending) {
    pending = (async () => {
      const sandbox = await Sandbox.get({ name: 'naivisense-sdg-demo', resume: true });
      const command = await sandbox.runCommand({
        cmd: '/vercel/naivisense/.venv/bin/python',
        args: ['/vercel/naivisense/backend/scripts/ensure_cloud_demo.py'],
      });
      if (command.exitCode !== 0) throw new Error('Demo startup failed');
      readyUntil = Date.now() + 15000;
    })().finally(() => { pending = undefined; });
  }
  await pending;
}

export default async function handler(req, res) {
  res.setHeader('Cache-Control', 'no-store');
  const requestOrigin = req.headers.origin;
  if (requestOrigin === origin) {
    res.setHeader('Access-Control-Allow-Origin', origin);
    res.setHeader('Vary', 'Origin');
  }
  if (req.method === 'OPTIONS') return res.status(204).end();
  if (req.method !== 'GET') return res.status(405).json({ error: 'Method not allowed' });
  try {
    await ensureReady();
    res.status(200).json({ ready: true, origin });
  } catch {
    res.status(503).json({ ready: false, error: 'The demo server is starting. Please retry shortly.' });
  }
}
