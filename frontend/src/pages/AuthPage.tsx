import { useEffect } from 'react';
import { AuthForm, useAuth, type AuthMode } from '../auth';
import { usePageTitle } from '../Layout';
import { navigate } from '../router';

export function AuthPage({ mode }: { mode: AuthMode }) {
  const { user } = useAuth();
  usePageTitle(mode === 'register' ? 'Регистрация' : 'Вход');

  useEffect(() => {
    if (user) navigate('/app', { replace: true });
  }, [user]);

  return (
    <div className="page container auth-page">
      <div className="auth-copy">
        <p className="eyebrow">{mode === 'register' ? 'Новый аккаунт' : 'С возвращением'}</p>
        <h1>{mode === 'register' ? <>Начните с <em>первой тренировки</em></> : <>Продолжим <em>с того места</em>, где остановились</>}</h1>
        <p className="lead">Один аккаунт для тренировок и для интервью по приглашению компаний.</p>
        <ul className="checklist">
          <li>Отчёты по тренировкам видите только вы.</li>
          <li>Компания получает ответы только своего интервью и только с вашего согласия.</li>
          <li>Пароль — от 10 символов.</li>
        </ul>
      </div>
      <AuthForm mode={mode} onModeChange={(next) => navigate(next === 'register' ? '/register' : '/login', { replace: true })} />
    </div>
  );
}
