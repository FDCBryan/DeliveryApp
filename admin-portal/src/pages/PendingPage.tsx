import { useState } from 'react';
import { useAuth } from '../lib/auth';
import { projectID, usingEmulator } from '../lib/firebase';

/**
 * Signed in, but with nothing to manage yet: a store owner an admin hasn't linked to a
 * store, or someone who should be an admin (granted by hand in the Firebase console).
 */
export default function PendingPage() {
  const { user, profile, signOut, recheck } = useAuth();
  const [checking, setChecking] = useState(false);
  const uid = user?.uid ?? '';
  const consoleURL = usingEmulator
    ? 'http://127.0.0.1:4000/firestore'
    : `https://console.firebase.google.com/project/${projectID}/firestore/databases/-default-/data`;
  const isOwner = profile?.role === 'storeOwner';

  const copyButton = (
    <button className="secondary small" style={{ marginLeft: 8 }} onClick={() => navigator.clipboard.writeText(uid)}>
      Copy
    </button>
  );

  return (
    <div className="center">
      <div className="card" style={{ maxWidth: 640 }}>
        {isOwner ? (
          <>
            <h1>Waiting for your store</h1>
            <p>
              Thanks, {profile?.name}. An admin needs to link <b>{user?.email}</b> to your store. Once they have, press the
              button below to open your store's orders.
            </p>
            <p className="muted">If they ask for your account ID: <code>{uid}</code>{copyButton}</p>
          </>
        ) : (
          <h1>This account has no access yet</h1>
        )}
        <details open={!isOwner} style={{ margin: '12px 0 18px' }}>
          <summary className="muted">Setting up an admin?</summary>
          <p>Admins are granted by hand in the Firebase console, so no one can make themselves an admin from the app or this portal.</p>
          <ol>
            <li>
              Open <a href={consoleURL} target="_blank" rel="noreferrer">Firestore Database → Data</a>.
            </li>
            <li>
              Start a collection named <code>admins</code> (or open it).
            </li>
            <li>
              Add a document with ID <code>{uid}</code>{copyButton} and one field, e.g. <code>email</code> ={' '}
              <code>{user?.email}</code>.
            </li>
            <li>Come back and press the button below.</li>
          </ol>
        </details>
        <div className="row">
          <button
            disabled={checking}
            onClick={async () => {
              setChecking(true);
              await recheck();
              setChecking(false);
            }}
          >
            Check again
          </button>
          <button className="secondary" onClick={() => signOut()}>Sign out</button>
        </div>
      </div>
    </div>
  );
}
