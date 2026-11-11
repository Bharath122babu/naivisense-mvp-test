# NaiviSense Frontend

Expo / React Native (TypeScript). One codebase builds the **web app** (Cloudflare Pages) and, wrapped by
[`capacitor/`](capacitor), the **Android APK**. The full setup and deployment guide is in the [root README](../README.md).

```bash
npm install
cp .env.example .env            # EXPO_PUBLIC_API_BASE_URL=http://127.0.0.1:8000/api/v1
npx expo start --web            # http://localhost:8081
```

| Command | What it does |
|---|---|
| `npx expo export --platform web` | Production web build into `dist/` (what Cloudflare Pages runs) |
| `npm run typecheck` | `tsc --noEmit` |
| `npm run test:contracts` | API client and payload tests (`tests/*.test.cjs`) |
| `npm run test:static` | Checks every app API call against `scripts/backend-routes.json` |

Notes for working on it:

* The API address is compiled in from `EXPO_PUBLIC_API_BASE_URL`; release builds require `https`.
* Session tokens live in SecureStore on native and `localStorage` on web (`src/api/kv.ts`).
* `Alert.alert` does nothing on react-native-web, so `src/lib/webAlert.ts` swaps in browser dialogs.
* If you add a backend route, run `python tools/export_route_registry.py` in `Backend/` to refresh `scripts/backend-routes.json`.
* `public/_headers` sets the Content-Security-Policy for Cloudflare Pages.
