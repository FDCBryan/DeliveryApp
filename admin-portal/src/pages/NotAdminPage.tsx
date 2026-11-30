import { useState } from 'react';
import { useAuth } from '../lib/auth';
import { projectID, usingEmulator } from '../lib/firebase';

/** Signed in but not in admins/{uid}: explain how to grant access (console only, on purpose). */
export default function NotAdminPage() {
  const { user, signOut, recheckAdmin } = useAuth();
  const [checking, setChecking] = useState(false);
  const uid = user?.uid ?? '';
  const consoleURL = usingEmulator
    ? 'http://127.0.0.1:4000/firestore'
    : `https://console.firebase.google.com/project/${projectID}/firestore/databases/-default-/data`;

  return (
    <div className="center">
      <div className="card" style={{ maxWidth: 640 }}>
        <h1>This account isn't an admin yet</h1>
        <p>
          Signed in as <b>{user?.email}</b>. Admins are granted by hand in the Firebase console, so no one can make
          themselves an admin from the app or this portal.
        </p>
        <ol>
          <li>
            Open <a href={consoleURL} target="_blank" rel="noreferrer">Firestore Database → Data</a>.
          </li>
          <li>
            Start a collection named <code>admins</code> (or open it).
          </li>
          <li>
            Add a document with ID <code>{uid}</code>
            <button className="secondary small" style={{ marginLeft: 8 }} onClick={() => navigator.clipboard.writeText(uid)}>
              Copy
            </button>{' '}
            and one field, e.g. <code>email</code> = <code>{user?.email}</code>.
          </li>
          <li>Come back and press the button below.</li>
        </ol>
        <div className="row">
          <button
            disabled={checking}
            onClick={async () => {
              setChecking(true);
              await recheckAdmin();
              setChecking(false);
            }}
          >
            I've added it, check again
          </button>
          <button className="secondary" onClick={() => signOut()}>Sign out</button>
        </div>
      </div>
    </div>
  );
}
