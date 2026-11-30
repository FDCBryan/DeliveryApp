import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { BrowserRouter } from 'react-router-dom';
import App from './App';
import { configMissing } from './lib/firebase';
import SetupPage from './pages/SetupPage';
import './styles.css';

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    {configMissing ? (
      <SetupPage />
    ) : (
      <BrowserRouter>
        <App />
      </BrowserRouter>
    )}
  </StrictMode>,
);
