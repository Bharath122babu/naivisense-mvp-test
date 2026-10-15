{{flutter_js}}
{{flutter_build_config}}

const bootMessage = document.getElementById('boot-message');
const retryButton = document.getElementById('boot-retry');
const slowStart = setTimeout(() => {
  if (bootMessage) bootMessage.textContent = 'Still loading. Please check your internet.';
  if (retryButton) retryButton.hidden = false;
}, 30000);
retryButton?.addEventListener('click', () => window.location.reload());

_flutter.loader.load({
  // The loader fetches CanvasKit before initializing the engine.
  // Keep it on our origin so startup works when Google's CDN is blocked.
  config: {canvasKitBaseUrl: 'canvaskit/'},
  onEntrypointLoaded: async function(engineInitializer) {
    try {
      const appRunner = await engineInitializer.initializeEngine();
      await appRunner.runApp();
      clearTimeout(slowStart);
      document.getElementById('boot-intro')?.remove();
    } catch (error) {
      clearTimeout(slowStart);
      if (bootMessage) bootMessage.textContent = 'The app could not start. Please try again.';
      if (retryButton) retryButton.hidden = false;
      console.error('NaiviSense startup failed', error);
    }
  },
});
