import { Navigate, Route, Routes } from 'react-router-dom';
import { AuthProvider, useAuth } from './lib/auth';
import Layout from './components/Layout';
import LoginPage from './pages/LoginPage';
import NotAdminPage from './pages/NotAdminPage';
import DashboardPage from './pages/DashboardPage';
import StoresPage from './pages/StoresPage';
import StoreEditPage from './pages/StoreEditPage';
import DeliverySettingsPage from './pages/DeliverySettingsPage';

function Gate() {
  const { user, admin, loading } = useAuth();
  if (loading) return <div className="center muted">Loading…</div>;
  if (!user) return <LoginPage />;
  if (!admin) return <NotAdminPage />;
  return (
    <Routes>
      <Route element={<Layout />}>
        <Route index element={<DashboardPage />} />
        <Route path="stores" element={<StoresPage />} />
        <Route path="stores/new" element={<StoreEditPage />} />
        <Route path="stores/:storeID" element={<StoreEditPage />} />
        <Route path="delivery" element={<DeliverySettingsPage />} />
        <Route path="*" element={<Navigate to="/" replace />} />
      </Route>
    </Routes>
  );
}

export default function App() {
  return (
    <AuthProvider>
      <Gate />
    </AuthProvider>
  );
}
