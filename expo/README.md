# NaiviSense mobile — Expo / React Native / TypeScript

This is the only mobile frontend in the clean distribution; Flutter files are not included.

Setup from the repository root: start the FastAPI backend with `tools/start_local_backend.ps1` (Windows) or `tools/start_local_backend.sh` (Linux/macOS). For Android emulator, set `.env` to `EXPO_PUBLIC_API_BASE_URL=http://10.0.2.2:8000/api/v1`. For iOS simulator on macOS, use `http://127.0.0.1:8000/api/v1`. These HTTP endpoints are **development-only**. Use HTTPS in release builds and on physical devices with actual data.

```bash
npm install
npm run typecheck
npm run test:contracts
npm run test:static
npx expo-doctor
npx expo start --clear
```

`npm run test:contracts` validates API client and payload logic, **not** the native app or live backend. The project root contains a disposable real HTTP client/backend smoke runner, `python tools/run_disposable_integration.py`.

Expo dependency installation and Android/iOS build have **not** been completed in the preparation environment. The package is development source, not a signed release.
