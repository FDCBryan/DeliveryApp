import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import StoreLogo from '../components/StoreLogo';
import { listStores, setStoreFlag } from '../lib/data';
import type { Store } from '../lib/types';

export default function StoresPage() {
  const [stores, setStores] = useState<Store[] | null>(null);
  const [error, setError] = useState<string | null>(null);

  const load = () => {
    setError(null);
    listStores().then(setStores).catch((e) => setError(e.message));
  };
  useEffect(load, []);

  const toggle = async (store: Store, flag: 'isOpen' | 'isFeatured') => {
    const value = !store[flag];
    setStores((current) => current?.map((s) => (s.id === store.id ? { ...s, [flag]: value } : s)) ?? null);
    try {
      await setStoreFlag(store.id, flag, value);
    } catch (e) {
      setError((e as Error).message);
      load();
    }
  };

  return (
    <>
      <div className="row" style={{ justifyContent: 'space-between', marginBottom: 20 }}>
        <h1 style={{ margin: 0 }}>Stores</h1>
        <Link className="button" to="/stores/new">Add store</Link>
      </div>
      {error && <p className="error">{error}</p>}
      <div className="card">
        {!stores ? (
          <p className="muted">Loading…</p>
        ) : stores.length === 0 ? (
          <p className="muted">No stores yet. Add the first one, and it appears in the app as soon as it's open.</p>
        ) : (
          <table>
            <thead>
              <tr>
                <th />
                <th>Store</th>
                <th>Cuisine</th>
                <th>Location</th>
                <th className="num">Time</th>
                <th>Owners</th>
                <th>Open</th>
                <th>Featured</th>
                <th />
              </tr>
            </thead>
            <tbody>
              {stores.map((store) => (
                <tr key={store.id}>
                  <td><StoreLogo store={store} /></td>
                  <td>
                    <b>{store.name}</b>
                    <div className="muted">{store.address?.line}</div>
                  </td>
                  <td>{store.cuisine}</td>
                  <td>{store.address?.latitude != null ? 'Pinned' : <span className="error-text">Not set</span>}</td>
                  <td className="num">{store.deliveryMinutes} min</td>
                  <td>{store.ownerIDs?.length ? <Link to={`/stores/${store.id}/orders`}>{store.ownerIDs.length} · orders</Link> : <span className="muted">None</span>}</td>
                  <td>
                    <label className="check">
                      <input type="checkbox" checked={store.isOpen} onChange={() => toggle(store, 'isOpen')} />
                      <span className={`badge ${store.isOpen ? 'open' : 'closed'}`}>{store.isOpen ? 'Open' : 'Closed'}</span>
                    </label>
                  </td>
                  <td>
                    <input type="checkbox" checked={store.isFeatured} onChange={() => toggle(store, 'isFeatured')} aria-label="Featured" />
                  </td>
                  <td><Link to={`/stores/${store.id}`}>Edit</Link></td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </div>
    </>
  );
}
