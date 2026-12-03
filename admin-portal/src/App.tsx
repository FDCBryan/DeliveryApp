import { Navigate, Route, Routes } from 'react-router-dom';
import { AuthProvider, useAuth } from './lib/auth';
import Layout from './components/Layout';
import LoginPage from './pages/LoginPage';
import PendingPage from './pages/PendingPage';
import DashboardPage from './pages/DashboardPage';
import StoresPage from './pages/StoresPage';
import StoreEditPage from './pages/StoreEditPage';
import StoreOrdersPage from './pages/StoreOrdersPage';
import DeliverySettingsPage from './pages/DeliverySettingsPage';
import CouriersPage from './pages/CouriersPage';
import ReviewsPage from './pages/ReviewsPage';

function Gate() {
  const { user, role, ownedStores, loading } = useAuth();
  if (loading) return <div className="center muted">Loading…</div>;
  if (!user) return <LoginPage />;
  if (role === 'pending') return <PendingPage />;

  if (role === 'owner') {
    // Store owners land on their (first) store's live orders.
    return (
      <Routes>
        <Route element={<Layout />}>
          <Route index element={<Navigate to={`/stores/${ownedStores[0].id}/orders`} replace />} />
          <Route path="stores/:storeID/orders" element={<StoreOrdersPage />} />
          <Route path="stores/:storeID/reviews" element={<ReviewsPage />} />
          <Route path="stores/:storeID" element={<StoreEditPage />} />
          <Route path="*" element={<Navigate to="/" replace />} />
        </Route>
      </Routes>
    );
  }

  return (
    <Routes>
      <Route element={<Layout />}>
        <Route index element={<DashboardPage />} />
        <Route path="stores" element={<StoresPage />} />
        <Route path="stores/new" element={<StoreEditPage />} />
        <Route path="stores/:storeID" element={<StoreEditPage />} />
        <Route path="stores/:storeID/orders" element={<StoreOrdersPage />} />
        <Route path="stores/:storeID/reviews" element={<ReviewsPage />} />
        <Route path="couriers" element={<CouriersPage />} />
        <Route path="reviews" element={<ReviewsPage />} />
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
