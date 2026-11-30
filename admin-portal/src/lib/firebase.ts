import { initializeApp, type FirebaseApp } from 'firebase/app';
import { connectAuthEmulator, getAuth, type Auth } from 'firebase/auth';
import { connectFirestoreEmulator, initializeFirestore, type Firestore } from 'firebase/firestore';

const env = import.meta.env;
export const usingEmulator = env.VITE_USE_EMULATOR === 'true';

const config = usingEmulator
  ? {
      // demo- projects only work with the emulator, so no real project is touched.
      apiKey: 'emulator-api-key-not-a-secret',
      authDomain: 'demo-deliveryapp.firebaseapp.com',
      projectId: 'demo-deliveryapp',
      appId: 'demo-app',
    }
  : {
      apiKey: env.VITE_FIREBASE_API_KEY,
      authDomain: env.VITE_FIREBASE_AUTH_DOMAIN,
      projectId: env.VITE_FIREBASE_PROJECT_ID,
      appId: env.VITE_FIREBASE_APP_ID,
    };

/** True when .env.local hasn't been filled in; the portal shows setup steps instead. */
export const configMissing = !usingEmulator && !(config.apiKey && config.projectId && config.appId);
export const projectID = config.projectId ?? '';

let services: { app: FirebaseApp; auth: Auth; db: Firestore } | undefined;

export function firebase() {
  if (!services) {
    const app = initializeApp(config);
    const auth = getAuth(app);
    const db = initializeFirestore(app, { ignoreUndefinedProperties: true });
    if (usingEmulator) {
      connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
      connectFirestoreEmulator(db, '127.0.0.1', 8080);
    }
    services = { app, auth, db };
  }
  return services;
}
