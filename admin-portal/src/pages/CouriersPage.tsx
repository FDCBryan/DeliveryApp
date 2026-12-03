import { useEffect, useState } from 'react';
import { listCouriers, setCourierApproved } from '../lib/data';
import type { UserProfile } from '../lib/types';

/** Admins approve each new courier before they can go online and take orders. */
export default function CouriersPage() {
  const [couriers, setCouriers] = useState<UserProfile[] | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [working, setWorking] = useState<string | null>(null);

  const load = () => {
    setError(null);
    listCouriers().then(setCouriers).catch((e) => setError(e.message));
  };
  useEffect(load, []);

  const setApproved = async (courier: UserProfile, approved: boolean) => {
    if (!approved && !window.confirm(`Remove approval from ${courier.name}? They go offline and can't take orders until approved again.`)) return;
    setWorking(courier.id);
    setError(null);
    try {
      await setCourierApproved(courier.id, approved);
      setCouriers((list) => list?.map((c) => (c.id === courier.id
        ? { ...c, isApproved: approved, isOnline: approved ? c.isOnline : false }
        : c)) ?? null);
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setWorking(null);
    }
  };

  const waiting = couriers?.filter((c) => !c.isApproved).length ?? 0;

  return (
    <>
      <h1>Couriers</h1>
      <p className="muted">
        New couriers sign up in the app and wait here. Approve someone once you've checked who they are; only approved couriers can go online and take orders.
      </p>
      {error && <p className="error">{error}</p>}
      <div className="card">
        {!couriers ? (
          <p className="muted">Loading…</p>
        ) : couriers.length === 0 ? (
          <p className="muted">No couriers have signed up yet.</p>
        ) : (
          <>
            {waiting > 0 && <p className="notice">{waiting} waiting for approval.</p>}
            <table>
              <thead>
                <tr><th>Name</th><th>Phone</th><th>Status</th><th /></tr>
              </thead>
              <tbody>
                {couriers.map((courier) => (
                  <tr key={courier.id}>
                    <td>{courier.name}</td>
                    <td>{courier.phone}</td>
                    <td>
                      {courier.isApproved
                        ? <span className="badge open">{courier.isOnline ? 'Approved · Online' : 'Approved · Offline'}</span>
                        : <span className="badge placed">Waiting for approval</span>}
                    </td>
                    <td className="num">
                      {courier.isApproved ? (
                        <button className="secondary small" disabled={working === courier.id} onClick={() => setApproved(courier, false)}>
                          Remove approval
                        </button>
                      ) : (
                        <button className="small" disabled={working === courier.id} onClick={() => setApproved(courier, true)}>
                          Approve
                        </button>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </>
        )}
      </div>
    </>
  );
}
