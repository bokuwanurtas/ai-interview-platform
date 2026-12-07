import '@fontsource/playfair/400.css';
import '@fontsource/playfair/400-italic.css';
import '@fontsource/playfair/500.css';
import '@fontsource/playfair/600.css';
import '@fontsource/playfair/700.css';
import '@fontsource/jetbrains-mono/400.css';
import '@fontsource/jetbrains-mono/500.css';
import { useEffect, useRef, type ReactNode } from 'react';
import { createRoot } from 'react-dom/client';
import { AuthProvider, RequireAuth, useAuth } from './auth';
import { Page, SiteFooter, SiteHeader } from './Layout';
import { AuthPage } from './pages/AuthPage';
import { CompanyPage } from './pages/CompanyPage';
import { DashboardPage } from './pages/DashboardPage';
import { DemoInvitePage } from './pages/DemoInvitePage';
import { HistoryPage } from './pages/HistoryPage';
import { LivePage } from './pages/LivePage';
import { ProfilePage } from './pages/ProfilePage';
import { HomePage } from './pages/HomePage';
import { InterviewPage } from './pages/InterviewPage';
import { InvitePage } from './pages/InvitePage';
import { NotFoundPage } from './pages/NotFoundPage';
import { PricingPage } from './pages/PricingPage';
import { useRoute } from './router';
import './styles.css';

const interviewPath = /^\/app\/interviews\/[0-9a-f-]{36}$/i;

/** Protected pages keep their heading and show the sign-in form in place of the content. */
function Protected({ title, children }: { title: string; children: ReactNode }) {
  const { user } = useAuth();
  if (user) return <>{children}</>;
  return <Page eyebrow="Кабинет" title={title}><RequireAuth>{children}</RequireAuth></Page>;
}

function CurrentPage() {
  const { path, key } = useRoute();
  if (path === '/') return <HomePage />;
  if (path === '/login') return <AuthPage mode="login" />;
  if (path === '/register') return <AuthPage mode="register" />;
  if (path === '/pricing') return <PricingPage />;
  if (path === '/invite') return <InvitePage />;
  if (path === '/app') return <Protected title="Кабинет"><DashboardPage /></Protected>;
  if (path === '/app/history') return <Protected title="История интервью"><HistoryPage /></Protected>;
  if (path === '/app/live') return <Protected title="Живое интервью"><LivePage /></Protected>;
  if (path === '/app/demo-invite') return <Protected title="Приглашение"><DemoInvitePage /></Protected>;
  if (path === '/app/profile') return <Protected title="Профиль"><ProfilePage /></Protected>;
  if (path === '/app/interviews/new' || interviewPath.test(path)) {
    return <Protected title="Интервью"><InterviewPage isNew={path === '/app/interviews/new'} routeKey={key} /></Protected>;
  }
  if (path === '/companies' || path === '/companies/new') {
    return <Protected title="Рабочее пространство компании"><CompanyPage /></Protected>;
  }
  return <NotFoundPage />;
}

function App() {
  const { error } = useAuth();
  const { key } = useRoute();
  const main = useRef<HTMLElement>(null);

  // Move keyboard and screen reader focus to the new page after navigation.
  useEffect(() => {
    if (key > 0) main.current?.focus({ preventScroll: true });
  }, [key]);

  return (
    <>
      <a className="skip-link" href="#content">К содержанию</a>
      <SiteHeader />
      <main id="content" ref={main} tabIndex={-1}>
        {error && <div className="container"><p role="alert">{error}</p></div>}
        <CurrentPage />
      </main>
      <SiteFooter />
    </>
  );
}

const root = document.getElementById('root');
if (!root) throw new Error('Missing application root');
createRoot(root).render(<AuthProvider><App /></AuthProvider>);
