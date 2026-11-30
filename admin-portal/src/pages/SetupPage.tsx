export default function SetupPage() {
  return (
    <div className="center">
      <div className="card" style={{ maxWidth: 620 }}>
        <h1>Connect the portal to Firebase</h1>
        <p>The portal needs your Firebase project's web settings:</p>
        <ol>
          <li>
            Firebase console → <b>Project settings</b> → <b>Your apps</b> → <b>Add app</b> → <b>Web</b>. Name it
            "Admin portal". Hosting can be set up later.
          </li>
          <li>
            Copy <code>admin-portal/.env.example</code> to <code>admin-portal/.env.local</code> and fill in{' '}
            <code>apiKey</code> and <code>appId</code> from the config Firebase shows.
          </li>
          <li>Restart <code>npm run dev</code>.</li>
        </ol>
        <p className="muted">
          To try it without a project, run <code>npm run dev:emulator</code> with the Firebase emulator running.
        </p>
      </div>
    </div>
  );
}
