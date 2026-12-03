import { NavLink, Outlet } from 'react-router-dom';
import { useAuth } from '../lib/auth';
import { projectID, usingEmulator } from '../lib/firebase';

export default function Layout() {
  const { user, role, ownedStores, signOut } = useAuth();
  return (
    <div className="shell">
      <nav className="sidebar">
        <div className="brand">{role === 'owner' ? 'DeliveryApp Stores' : 'DeliveryApp Admin'}</div>
        {role === 'owner' ? (
          ownedStores.map((store) => (
            <div key={store.id} className="nav-group">
              {ownedStores.length > 1 && <div className="nav-heading">{store.name}</div>}
              <NavLink to={`/stores/${store.id}/orders`}>Orders</NavLink>
              <NavLink to={`/stores/${store.id}/reviews`}>Reviews</NavLink>
              <NavLink to={`/stores/${store.id}`} end>Store and menu</NavLink>
            </div>
          ))
        ) : (
          <>
            <NavLink to="/" end>Dashboard</NavLink>
            <NavLink to="/stores">Stores</NavLink>
            <NavLink to="/couriers">Couriers</NavLink>
            <NavLink to="/reviews">Reviews</NavLink>
            <NavLink to="/delivery">Delivery fees</NavLink>
          </>
        )}
        <div className="spacer" />
        <span className="env">{usingEmulator ? 'LOCAL EMULATOR' : projectID}</span>
        <div className="who">{user?.email}</div>
        <button className="secondary small" onClick={() => signOut()}>Sign out</button>
      </nav>
      <main>
        <Outlet />
      </main>
    </div>
  );
}
