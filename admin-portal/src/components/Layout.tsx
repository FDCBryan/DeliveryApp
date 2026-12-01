import { NavLink, Outlet } from 'react-router-dom';
import { useAuth } from '../lib/auth';
import { projectID, usingEmulator } from '../lib/firebase';

export default function Layout() {
  const { user, signOut } = useAuth();
  return (
    <div className="shell">
      <nav className="sidebar">
        <div className="brand">DeliveryApp Admin</div>
        <NavLink to="/" end>Dashboard</NavLink>
        <NavLink to="/stores">Stores</NavLink>
        <NavLink to="/delivery">Delivery fees</NavLink>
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
