import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { countOrdersByStatus, countUsers, listStores, ordersSince, recentOrders } from '../lib/data';
import { formatMoney } from '../lib/money';
import { countByStatus, dailyTotals, revenue, startOfDay, type DayTotal } from '../lib/stats';
import { ORDER_STATUSES, STATUS_LABELS, type Order, type OrderStatus } from '../lib/types';

type Dashboard = {
  todayOrders: number;
  todayRevenue: number;
  todayByStatus: Record<OrderStatus, number>;
  week: DayTotal[];
  activeNow: number;
  stores: number;
  openStores: number;
  couriers: number;
  customers: number;
  recent: Order[];
};

async function loadDashboard(now: Date): Promise<Dashboard> {
  const weekStart = startOfDay(now);
  weekStart.setDate(weekStart.getDate() - 6);
  const [weekOrders, recent, stores, couriers, customers, placed, accepted, pickedUp] = await Promise.all([
    ordersSince(weekStart),
    recentOrders(10),
    listStores(),
    countUsers('courier'),
    countUsers('customer'),
    countOrdersByStatus('placed'),
    countOrdersByStatus('accepted'),
    countOrdersByStatus('pickedUp'),
  ]);
  const today = weekOrders.filter((o) => o.createdAt >= startOfDay(now));
  return {
    todayOrders: today.length,
    todayRevenue: revenue(today),
    todayByStatus: countByStatus(today),
    week: dailyTotals(weekOrders, now),
    activeNow: placed + accepted + pickedUp,
    stores: stores.length,
    openStores: stores.filter((s) => s.isOpen).length,
    couriers,
    customers,
    recent,
  };
}

export default function DashboardPage() {
  const [data, setData] = useState<Dashboard | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [loadedAt, setLoadedAt] = useState(new Date());

  const refresh = () => {
    const now = new Date();
    setError(null);
    loadDashboard(now)
      .then((d) => {
        setData(d);
        setLoadedAt(now);
      })
      .catch((e) => setError(e.message));
  };
  useEffect(refresh, []);

  return (
    <>
      <div className="row" style={{ justifyContent: 'space-between', marginBottom: 20 }}>
        <h1 style={{ margin: 0 }}>Dashboard</h1>
        <div className="row">
          <span className="muted">Updated {loadedAt.toLocaleTimeString()}</span>
          <button className="secondary small" onClick={refresh}>Refresh</button>
        </div>
      </div>
      {error && <p className="error">Couldn't load the dashboard: {error}</p>}
      {!data ? (
        !error && <p className="muted">Loading…</p>
      ) : (
        <>
          <div className="grid stats">
            <Stat label="Orders today" value={String(data.todayOrders)} />
            <Stat label="Revenue today (delivered)" value={formatMoney(data.todayRevenue)} />
            <Stat label="Active orders now" value={String(data.activeNow)} />
            <Stat label="Stores open" value={`${data.openStores} / ${data.stores}`} />
            <Stat label="Couriers" value={String(data.couriers)} />
            <Stat label="Customers" value={String(data.customers)} />
          </div>

          <div className="grid two">
            <div className="card">
              <h2>Revenue, last 7 days</h2>
              <WeekChart week={data.week} />
            </div>
            <div className="card">
              <h2>Today by status</h2>
              <div className="status-list">
                {ORDER_STATUSES.map((status) => (
                  <div key={status} className="line">
                    <span className={`badge ${status}`}>{STATUS_LABELS[status]}</span>
                    <b>{data.todayByStatus[status]}</b>
                  </div>
                ))}
              </div>
            </div>
          </div>

          <div className="card">
            <h2>Recent orders</h2>
            {data.recent.length === 0 ? (
              <p className="muted">No orders yet. They'll appear here as customers order in the app.</p>
            ) : (
              <table>
                <thead>
                  <tr>
                    <th>Placed</th>
                    <th>Store</th>
                    <th>Customer</th>
                    <th>Courier</th>
                    <th>Status</th>
                    <th className="num">Total</th>
                  </tr>
                </thead>
                <tbody>
                  {data.recent.map((order) => (
                    <tr key={order.id}>
                      <td>{order.createdAt.toLocaleString(undefined, { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' })}</td>
                      <td><Link to={`/stores/${order.storeID}`}>{order.storeName}</Link></td>
                      <td>{order.customerName}</td>
                      <td>{order.courierName ?? <span className="muted">—</span>}</td>
                      <td><span className={`badge ${order.status}`}>{STATUS_LABELS[order.status]}</span></td>
                      <td className="num">{formatMoney(order.total)}</td>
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

function Stat({ label, value }: { label: string; value: string }) {
  return (
    <div className="card stat" style={{ marginBottom: 0 }}>
      <div className="label">{label}</div>
      <div className="value">{value}</div>
    </div>
  );
}

function WeekChart({ week }: { week: DayTotal[] }) {
  const max = Math.max(1, ...week.map((d) => d.revenue));
  return (
    <div className="bars" role="img" aria-label="Delivered revenue per day for the last 7 days">
      {week.map((day) => (
        <div key={day.day.toISOString()} className="bar" title={`${day.orders} orders`}>
          <span className="amount">{day.revenue ? formatMoney(day.revenue) : ''}</span>
          <div className="fill" style={{ height: `${(day.revenue / max) * 100}%` }} />
          <span className="day">{day.label}</span>
        </div>
      ))}
    </div>
  );
}
