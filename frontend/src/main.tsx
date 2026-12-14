import { PricingPanel } from './PricingPanel';
import { useEffect, useState } from 'react';
import { createRoot } from 'react-dom/client';
import { AuthPanel } from './AuthPanel';
import { CatalogPanel } from './CatalogPanel';
import './styles.css';

function App() {
  const [status, setStatus] = useState('Проверяем подключение…');

  useEffect(() => {
    const controller = new AbortController();
    fetch('/actuator/health', { signal: controller.signal })
      .then(async (response) => {
        if (!response.ok) throw new Error('Health request failed');
        const health: { status?: string } = await response.json();
        setStatus(health.status === 'UP' ? 'Сервер и база данных доступны' : 'Сервер не готов');
      })
      .catch(() => {
        if (!controller.signal.aborted) setStatus('Сервер недоступен');
      });
    return () => controller.abort();
  }, []);

  return (
    <main>
      <h1>Платформа IT-собеседований</h1>
      <p>Локальный стенд для тренировочных интервью</p>
      <p role="status">{status}</p>
      <AuthPanel />
      <CatalogPanel />
      <PricingPanel />
    </main>
  );
}

const root = document.getElementById('root');
if (!root) throw new Error('Missing application root');
createRoot(root).render(<App />);
