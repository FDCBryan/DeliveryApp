import { useEffect, useState } from 'react';
import { listOwnerAccounts, setStoreOwners } from '../lib/data';
import type { UserProfile } from '../lib/types';

type Props = {
  storeID: string;
  ownerIDs: string[];
  onChange: (ownerIDs: string[]) => void;
};

/**
 * Admins only: who runs this store in the portal. Linking the first owner turns on the
 * store's confirm → preparing → ready steps for new orders.
 */
export default function OwnersEditor({ storeID, ownerIDs, onChange }: Props) {
  const [accounts, setAccounts] = useState<UserProfile[] | null>(null);
  const [picked, setPicked] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    listOwnerAccounts().then(setAccounts).catch((e) => setError(e.message));
  }, []);

  const save = async (next: string[]) => {
    setBusy(true);
    setError(null);
    try {
      await setStoreOwners(storeID, next);
      onChange(next);
      setPicked('');
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setBusy(false);
    }
  };

  const byID = new Map((accounts ?? []).map((a) => [a.id, a]));
  const available = (accounts ?? []).filter((a) => !ownerIDs.includes(a.id));

  return (
    <div className="card">
      <h2>Store owners</h2>
      <p className="muted">
        Owners sign up with “Create a store account” on the sign-in page, then appear here. Linked owners run this
        store's orders, details, hours and menu. While a store has owners, each new order waits for them to confirm it
        before couriers see it.
      </p>
      {ownerIDs.length === 0 ? (
        <p>No owners: orders go straight to couriers.</p>
      ) : (
        <table>
          <tbody>
            {ownerIDs.map((id) => {
              const account = byID.get(id);
              return (
                <tr key={id}>
                  <td><b>{account?.name ?? 'Unknown account'}</b><div className="muted">{account?.phone ?? id}</div></td>
                  <td className="num">
                    <button type="button" className="danger small" disabled={busy} onClick={() => save(ownerIDs.filter((x) => x !== id))}>
                      Remove
                    </button>
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
      )}
      <div className="row" style={{ marginTop: 12 }}>
        <select value={picked} onChange={(e) => setPicked(e.target.value)} disabled={!accounts || available.length === 0}>
          <option value="">{accounts === null ? 'Loading accounts…' : available.length ? 'Choose a store account…' : 'No other store accounts yet'}</option>
          {available.map((a) => (
            <option key={a.id} value={a.id}>{a.name} · {a.phone}</option>
          ))}
        </select>
        <button type="button" disabled={!picked || busy} onClick={() => save([...ownerIDs, picked])}>Add owner</button>
      </div>
      {error && <p className="error">{error}</p>}
    </div>
  );
}
