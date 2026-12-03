import { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { getStore, markCollected, rejectOrder, setStoreFlag, setStoreStatus, watchStoreOrders } from '../lib/data';
import { describeDay, isWithinHours, manilaWeekdayAndMinute } from '../lib/hours';
import { formatMoney } from '../lib/money';
import { itemSummary, optionsText } from '../lib/options';
import { ACTION_LABELS, groupStoreOrders, scheduleText, storeActions, storeOrderLabel, type StoreAction } from '../lib/storeOrders';
import { useAuth } from '../lib/auth';
import type { Order, Store } from '../lib/types';

/**
 * A store's orders, live: confirm or decline new ones, mark them ready for the courier, and
 * mark pickup orders collected.
 */
export default function StoreOrdersPage() {
  const { storeID = '' } = useParams();
  const { role } = useAuth();
  const [store, setStore] = useState<Store | null>(null);
  const [orders, setOrders] = useState<Order[] | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [working, setWorking] = useState<string | null>(null);

  useEffect(() => {
    setOrders(null);
    setError(null);
    getStore(storeID).then(setStore).catch((e) => setError(e.message));
    return watchStoreOrders(storeID, setOrders, (e) => setError(e.message));
  }, [storeID]);

  const act = async (order: Order, action: StoreAction) => {
    if (action === 'reject' && !window.confirm(`Decline ${order.customerName}'s order? It will be cancelled.`)) return;
    setWorking(order.id);
    setError(null);
    try {
      if (action === 'reject') await rejectOrder(order.id);
      else if (action === 'collected') await markCollected(order.id);
      else await setStoreStatus(order.id, action === 'confirm' ? 'preparing' : 'ready');
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setWorking(null);
    }
  };

  const toggleOpen = async () => {
    if (!store) return;
    const isOpen = !store.isOpen;
    setStore({ ...store, isOpen });
    try {
      await setStoreFlag(store.id, 'isOpen', isOpen);
    } catch (e) {
      setStore({ ...store, isOpen: !isOpen });
      setError((e as Error).message);
    }
  };

  const groups = groupStoreOrders(orders ?? []);
  const owned = (store?.ownerIDs?.length ?? 0) > 0;
  const today = manilaWeekdayAndMinute(new Date()).weekday;
  const takingOrders = store ? store.isOpen && isWithinHours(store.hours, new Date()) : false;

  const card = (order: Order) => (
    <div key={order.id} className={`order-card ${order.storeStatus === 'new' && order.status === 'placed' ? 'new' : ''}`}>
      <div className="row" style={{ justifyContent: 'space-between' }}>
        <b>{order.customerName}</b>
        <span className="muted">{order.createdAt.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' })}</span>
      </div>
      {(order.fulfillment === 'pickup' || order.scheduledFor) && (
        <div className="row" style={{ gap: 6, marginTop: 4 }}>
          {order.fulfillment === 'pickup' && <span className="badge pickup">Pickup</span>}
          {order.scheduledFor && <span className="badge scheduled">For {scheduleText(order.scheduledFor)}</span>}
        </div>
      )}
      <ul className="items">
        {order.items.map((item, index) => (
          <li key={index}>
            {item.quantity}× {item.name}
            {optionsText(item) && <div className="muted small">{optionsText(item)}</div>}
            {item.note && <div className="note">“{item.note}”</div>}
          </li>
        ))}
      </ul>
      {order.storeNote && <p className="note">Note: {order.storeNote}</p>}
      <div className="row" style={{ justifyContent: 'space-between' }}>
        <span className="muted">{storeOrderLabel(order)}</span>
        <b>{formatMoney(order.subtotal)}</b>
      </div>
      {storeActions(order).length > 0 && (
        <div className="row end" style={{ marginTop: 10 }}>
          {storeActions(order).map((action) => (
            <button
              key={action}
              className={action === 'reject' ? 'danger small' : 'small'}
              disabled={working === order.id}
              onClick={() => act(order, action)}
            >
              {ACTION_LABELS[action]}
            </button>
          ))}
        </div>
      )}
    </div>
  );

  const column = (title: string, list: Order[], empty: string) => (
    <div className="card">
      <h2>{title} {list.length > 0 && <span className="muted">({list.length})</span>}</h2>
      {list.length ? list.map(card) : <p className="muted">{empty}</p>}
    </div>
  );

  return (
    <>
      {role === 'admin' && <p><Link to={`/stores/${storeID}`}>← {store?.name ?? 'Store'}</Link></p>}
      <div className="row" style={{ justifyContent: 'space-between', marginBottom: 20 }}>
        <h1 style={{ margin: 0 }}>{store?.name ?? 'Store'} orders</h1>
        {store && (
          <label className="check">
            <input type="checkbox" checked={store.isOpen} onChange={toggleOpen} />
            <span className={`badge ${takingOrders ? 'open' : 'closed'}`}>
              {takingOrders ? 'Taking orders' : store.isOpen ? 'Outside opening hours' : 'Closed'}
            </span>
          </label>
        )}
      </div>
      {store?.hours && <p className="muted">Today's hours: {describeDay(store.hours, today)}</p>}
      {store && !owned && (
        <p className="notice">This store has no owners linked, so its orders go straight to couriers and there's nothing to confirm here.</p>
      )}
      {error && <p className="error">{error}</p>}
      {orders === null && !error ? (
        <p className="muted">Loading…</p>
      ) : (
        <>
          <div className="columns">
            {column('New', groups.incoming, 'No new orders. They appear here the moment a customer orders.')}
            {column('Preparing', groups.preparing, 'Nothing being prepared.')}
            {column('Ready for pickup', groups.ready, 'Nothing waiting for a courier or customer.')}
          </div>
          <div className="card">
            <h2>Other orders</h2>
            {groups.done.length === 0 ? (
              <p className="muted">None yet.</p>
            ) : (
              <table>
                <thead>
                  <tr><th>Placed</th><th>Customer</th><th>Items</th><th>Status</th><th className="num">Subtotal</th></tr>
                </thead>
                <tbody>
                  {groups.done.map((order) => (
                    <tr key={order.id}>
                      <td>{order.createdAt.toLocaleString([], { month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' })}</td>
                      <td>{order.customerName}</td>
                      <td>{order.items.map(itemSummary).join(', ')}</td>
                      <td>{storeOrderLabel(order)}</td>
                      <td className="num">{formatMoney(order.subtotal)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
          </div>
        </>
      )}
    </>
  );
}
