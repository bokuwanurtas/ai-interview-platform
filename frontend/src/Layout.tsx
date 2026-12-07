import { useEffect, type ReactNode } from 'react';
import { useAuth } from './auth';
import { Link, useRoute } from './router';

const siteName = 'Платформа IT-собеседований';

type NavLink = { to: string; label: string; section?: string };

const publicLinks: NavLink[] = [
  { to: '/', label: 'Главная' },
  { to: '/pricing', label: 'Тарифы' },
];

const appLinks: NavLink[] = [
  { to: '/app', label: 'Главная' },
  { to: '/app/live', label: 'Практика' },
  { to: '/app/interviews/new', label: 'Интервью', section: '/app/interviews/' },
  { to: '/app/history', label: 'История' },
  { to: '/app/profile', label: 'Профиль' },
  { to: '/companies', label: 'Компания' },
  { to: '/pricing', label: 'Тарифы' },
];

export function SiteHeader() {
  const { user, signOut } = useAuth();
  const { path } = useRoute();
  const links = user ? appLinks : publicLinks;

  return (
    <header className="site-header">
      <div className="container site-header-inner">
        <Link className="brand" to={user ? '/app' : '/'} aria-label={siteName}>
          <span className="brand-mark" aria-hidden="true">I</span>
          <span className="brand-name">{siteName}</span>
        </Link>
        <nav aria-label="Разделы">
          {links.map((link) => (
            <Link key={link.to} to={link.to}
              data-active={path === link.to || Boolean(link.section && path.startsWith(link.section))}>
              {link.label}
            </Link>
          ))}
        </nav>
        <div className="header-actions">
          {user
            ? <button type="button" className="small" onClick={() => { void signOut(); }}>Выйти</button>
            : <Link className="button small" to="/login">Войти</Link>}
        </div>
      </div>
    </header>
  );
}

export function SiteFooter() {
  return (
    <footer className="site-footer">
      <div className="container site-footer-inner">
        <p>Локальный демо-стенд. Используются только синтетические данные.</p>
        <p>Приватные результаты тренировок не передаются работодателям.</p>
      </div>
    </footer>
  );
}

export function usePageTitle(title: string) {
  useEffect(() => { document.title = title + ' · ' + siteName; }, [title]);
}

/** Shared page frame: editorial heading block, then the page body. */
export function Page({ eyebrow, title, lead, children, aside }: {
  eyebrow: string; title: string; lead?: string; children: ReactNode; aside?: ReactNode;
}) {
  usePageTitle(title);
  return (
    <div className="page container">
      <header className="page-head">
        <p className="eyebrow">{eyebrow}</p>
        <h1>{title}</h1>
        {lead && <p className="lead">{lead}</p>}
      </header>
      {aside
        ? <div className="page-grid">
            <div className="page-main">{children}</div>
            <aside className="page-aside">{aside}</aside>
          </div>
        : <div className="page-main">{children}</div>}
    </div>
  );
}

/** Small editorial note for page sidebars. */
export function Note({ title, children }: { title: string; children: ReactNode }) {
  return (
    <div className="note">
      <h2>{title}</h2>
      {children}
    </div>
  );
}
