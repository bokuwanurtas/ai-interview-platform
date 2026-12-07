import { createContext, useContext, useEffect, useState, type FormEvent, type ReactNode } from 'react';
import { ApiError, login, logout, profile, register, type User } from './api';
import { canLeave, navigate } from './router';

function errorMessage(error: unknown) {
  if (!(error instanceof ApiError)) return 'Сервер недоступен. Попробуйте ещё раз.';
  if (error.status === 429) return 'Слишком много запросов. Повторите попытку позже.';
  if (error.code === 'INVALID_CREDENTIALS') return 'Неверная почта или пароль.';
  if (error.status === 409) return 'Регистрация недоступна для этих данных.';
  if (error.status === 400) return 'Проверьте поля формы. Пароль — от 10 символов и до 72 байт.';
  return 'Запрос не выполнен. Попробуйте ещё раз.';
}

type Auth = {
  user?: User;
  checking: boolean;
  error: string;
  signedIn: (user: User) => void;
  profileChanged: (user: User) => void;
  signOut: () => Promise<void>;
};

const AuthContext = createContext<Auth | undefined>(undefined);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [user, setUser] = useState<User>();
  const [checking, setChecking] = useState(true);
  const [error, setError] = useState('');

  useEffect(() => {
    let active = true;
    profile()
      .then((result) => { if (active) setUser(result); })
      .catch((failure: unknown) => {
        if (active && !(failure instanceof ApiError && failure.status === 401)) setError(errorMessage(failure));
      })
      .finally(() => { if (active) setChecking(false); });
    return () => { active = false; };
  }, []);

  async function signOut() {
    if (!canLeave()) return;
    setError('');
    try {
      await logout();
      setUser(undefined);
      navigate('/login');
    } catch (failure) {
      setError(errorMessage(failure));
    }
  }

  const value: Auth = {
    user, checking, error,
    signedIn: (account) => { setError(''); setUser(account); },
    profileChanged: setUser,
    signOut,
  };
  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth() {
  const auth = useContext(AuthContext);
  if (!auth) throw new Error('useAuth must be used inside AuthProvider');
  return auth;
}

export type AuthMode = 'login' | 'register';

export function AuthForm({ mode, onModeChange, onSuccess }: {
  mode: AuthMode; onModeChange: (mode: AuthMode) => void; onSuccess?: () => void;
}) {
  const { signedIn } = useAuth();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const creating = mode === 'register';

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const data = new FormData(form);
    const credentials = { email: String(data.get('email')), password: String(data.get('password')) };
    setBusy(true);
    setError('');
    try {
      if (creating) await register(credentials, String(data.get('displayName') ?? '') || undefined);
      const account = await login(credentials);
      form.reset();
      signedIn(account);
      onSuccess?.();
    } catch (failure) {
      setError(errorMessage(failure));
    } finally {
      setBusy(false);
    }
  }

  return (
    <section className="panel-auth" aria-labelledby="auth-heading">
      <h2 id="auth-heading">{creating ? 'Регистрация' : 'Вход'}</h2>
      <form onSubmit={submit}>
        <label>Почта <input name="email" type="email" autoComplete="email" required maxLength={254} /></label>
        {creating && <label>Имя <input name="displayName" autoComplete="name" maxLength={120} /></label>}
        <label>Пароль <input name="password" type="password" required minLength={10}
          autoComplete={creating ? 'new-password' : 'current-password'} /></label>
        <div className="actions">
          <button disabled={busy}>{creating ? 'Создать аккаунт' : 'Войти'}</button>
          <button type="button" disabled={busy} onClick={() => { setError(''); onModeChange(creating ? 'login' : 'register'); }}>
            {creating ? 'У меня есть аккаунт' : 'Создать аккаунт'}
          </button>
        </div>
      </form>
      {busy && <p role="status">Выполняем запрос…</p>}
      {error && <p role="alert">{error}</p>}
    </section>
  );
}

/** Shows the sign-in form in place of a protected page. Real access checks stay on the backend. */
export function RequireAuth({ children }: { children: ReactNode }) {
  const { user, checking } = useAuth();
  const [mode, setMode] = useState<AuthMode>('login');
  if (checking) return <p role="status">Проверяем вход…</p>;
  if (!user) return (
    <div className="auth-gate">
      <p className="lead">Войдите, чтобы открыть эту страницу. После входа вы останетесь здесь.</p>
      <AuthForm mode={mode} onModeChange={setMode} />
    </div>
  );
  return <>{children}</>;
}
