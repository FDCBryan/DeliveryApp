import { useState, type FormEvent } from 'react';
import { authMessage, useAuth } from '../lib/auth';

/** Sign in, or create a store account. A new account waits until an admin links it to a store. */
export default function LoginPage() {
  const { signIn, signUp } = useAuth();
  const [mode, setMode] = useState<'signIn' | 'signUp'>('signIn');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const submit = async (event: FormEvent) => {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      if (mode === 'signIn') await signIn(email, password);
      else await signUp({ email, password, name, phone });
    } catch (e) {
      setError(authMessage(e));
    } finally {
      setBusy(false);
    }
  };

  const switchMode = () => {
    setMode(mode === 'signIn' ? 'signUp' : 'signIn');
    setError(null);
  };

  return (
    <div className="center">
      <div className="card auth">
        <h1>{mode === 'signIn' ? 'DeliveryApp portal' : 'Create a store account'}</h1>
        {mode === 'signUp' && (
          <p className="muted">For restaurant owners and staff. After you sign up, an admin links your account to your store.</p>
        )}
        <form onSubmit={submit}>
          {mode === 'signUp' && (
            <>
              <label className="field">
                Your name
                <input type="text" autoComplete="name" value={name} onChange={(e) => setName(e.target.value)} required />
              </label>
              <label className="field">
                Phone
                <input type="text" autoComplete="tel" value={phone} onChange={(e) => setPhone(e.target.value)} required />
              </label>
            </>
          )}
          <label className="field">
            Email
            <input type="email" autoComplete="username" value={email} onChange={(e) => setEmail(e.target.value)} required />
          </label>
          <label className="field">
            Password
            <input
              type="password"
              autoComplete={mode === 'signIn' ? 'current-password' : 'new-password'}
              minLength={8}
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              required
            />
          </label>
          {error && <div className="error">{error}</div>}
          <button disabled={busy}>{mode === 'signIn' ? 'Sign in' : 'Create account'}</button>
        </form>
        <p className="muted" style={{ marginTop: 16 }}>
          {mode === 'signIn' ? 'Run a store? ' : 'Have an account? '}
          <a href="#" onClick={(e) => { e.preventDefault(); switchMode(); }}>
            {mode === 'signIn' ? 'Create a store account' : 'Sign in'}
          </a>
        </p>
      </div>
    </div>
  );
}
