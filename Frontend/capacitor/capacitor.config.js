// Capacitor reads this file. NAIVISENSE_APP_URL is the HTTPS origin of the Cloudflare Pages site the APK loads.
const raw = (process.env.NAIVISENSE_APP_URL || '').trim().replace(/\/+$/, '');
if (!/^https:\/\/[^/\s?#]+$/.test(raw)) {
  throw new Error('Set NAIVISENSE_APP_URL to the HTTPS origin of your Cloudflare Pages site, e.g. https://naivisense.pages.dev');
}

module.exports = {
  appId: 'com.naivisense.app',
  appName: 'NaiviSense',
  webDir: 'www',
  server: {
    url: raw,
    cleartext: false,
    // Shown from the app's own files when the site cannot be reached (no network, server asleep).
    errorPath: 'offline.html',
    allowNavigation: [new URL(raw).host],
  },
  android: {
    allowMixedContent: false,
    backgroundColor: '#F5F8FC',
    webContentsDebuggingEnabled: false,
  },
  plugins: {
    SplashScreen: {
      launchShowDuration: 2500,
      launchAutoHide: true,
      launchFadeOutDuration: 300,
      backgroundColor: '#F5F8FC',
      androidScaleType: 'CENTER_INSIDE',
      showSpinner: false,
    },
  },
};
