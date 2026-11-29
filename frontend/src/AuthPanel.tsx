import { InvitationPanel } from './CorporateInterview';
import { CompanyPanel } from './CompanyPanel';
import { useEffect, useState, type FormEvent } from 'react';
import { PracticePanel } from './PracticePanel';
import { ApiError, login, logout, profile, register, type User } from './api';

function errorMessage(error: unknown) {
  if (!(error instanceof ApiError)) return 'Сервер недоступен. Попробуйте ещё раз.';
  if (error.status === 429) return 'Слишком много запросов. Повторите попытку позже.';
  if (error.code === 'INVALID_CREDENTIALS') return 'Неверная почта или пароль.';
  if (error.status === 409) return 'Регистрация недоступна для этих данных.';
  if (error.status === 400) return 'Проверьте поля формы. Пароль — от 10 символов и до 72 байт.';
  return 'Запрос не выполнен. Попробуйте ещё раз.';
}

export function AuthPanel() {
  const [user, setUser] = useState<User>();
  const [creating, setCreating] = useState(window.location.pathname === '/register');
  const [busy, setBusy] = useState(true);
  const [error, setError] = useState('');

  useEffect(() => {
    let active = true;
    profile()
      .then((result) => { if (active) setUser(result); })
      .catch((failure: unknown) => {
        if (active && !(failure instanceof ApiError && failure.status === 401)) {
          setError(errorMessage(failure));
        }
      })
      .finally(() => { if (active) setBusy(false); });
    return () => { active = false; };
  }, []);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const data = new FormData(form);
    const credentials = { email: String(data.get('email')), password: String(data.get('password')) };
    setBusy(true);
    setError('');
    try {
      if (creating) {
        await register(credentials, String(data.get('displayName') ?? '') || undefined);
        setCreating(false);
      }
      const account = await login(credentials);
      form.reset();
      setUser(account);
      if (!window.location.pathname.startsWith('/app/interviews/') && window.location.pathname !== '/invite') window.history.replaceState(null, '', '/');
    } catch (failure) {
      setError(errorMessage(failure));
    } finally {
      setBusy(false);
    }
  }

  async function signOut() {
    setBusy(true);
    setError('');
    try {
      await logout();
      setUser(undefined);
      window.history.replaceState(null, '', '/login');
    } catch (failure) {
      setError(errorMessage(failure));
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
    <section aria-labelledby="auth-heading">
      <h2 id="auth-heading">{user ? 'Ваш аккаунт' : creating ? 'Регистрация' : 'Вход'}</h2>
      {user ? (
        <>
          <p>{user.displayName || user.email}</p>
          <button type="button" disabled={busy} onClick={signOut}>Выйти</button>
        </>
      ) : (
        <form onSubmit={submit}>
          <label>Почта <input name="email" type="email" autoComplete="email" required maxLength={254} /></label>
          {creating && <label>Имя <input name="displayName" autoComplete="name" maxLength={120} /></label>}
          <label>Пароль <input name="password" type="password" required minLength={10}
            autoComplete={creating ? 'new-password' : 'current-password'} /></label>
          <div className="actions">
            <button disabled={busy}>{creating ? 'Создать аккаунт' : 'Войти'}</button>
            <button type="button" disabled={busy} onClick={() => { setCreating(!creating); setError(''); if (!window.location.pathname.startsWith('/app/interviews/') && window.location.pathname !== '/invite') window.history.replaceState(null, '', creating ? '/login' : '/register'); }}>
              {creating ? 'У меня есть аккаунт' : 'Создать аккаунт'}
            </button>
          </div>
        </form>
      )}
      {busy && <p role="status">Выполняем запрос…</p>}
      {error && <p role="alert">{error}</p>}
    </section>
    <InvitationPanel signedIn={Boolean(user)} />
    {user && <PracticePanel key={'practice:' + user.id} />}
    {user && <CompanyPanel key={'company:' + user.id} />}
    </>
  );
}
