import { useState, type FormEvent } from 'react';
import { ApiError, updateProfile } from '../api';
import { useAuth } from '../auth';
import { languageOptions } from '../ChoiceGroup';
import { Page } from '../Layout';

function uiLocaleLabel(locale: string | null) {
  if (locale === 'KZ') return 'Қазақша';
  if (locale === 'EN') return 'English';
  return 'Русский (интерфейс приложения)';
}

function languageLabel(language: string | null) {
  return languageOptions.find((option) => option.value === language)?.label ?? 'Русский';
}

function saveMessage(error: unknown) {
  if (!(error instanceof ApiError)) return 'Сервер недоступен. Попробуйте ещё раз.';
  if (error.status === 400) return 'Проверьте имя: не больше 120 символов.';
  if (error.status === 401) return 'Сессия входа истекла. Войдите снова.';
  if (error.status === 429) return 'Слишком много запросов. Повторите попытку позже.';
  return 'Профиль не сохранён. Попробуйте ещё раз.';
}

export function ProfilePage() {
  const { user, profileChanged, signOut } = useAuth();
  const [editing, setEditing] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  if (!user) return null;
  const name = user.displayName?.trim() || user.email;

  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const data = new FormData(event.currentTarget);
    setBusy(true);
    setError('');
    try {
      profileChanged(await updateProfile({
        displayName: String(data.get('displayName') ?? '').trim(),
        preferredLanguage: String(data.get('preferredLanguage')),
      }));
      setEditing(false);
    } catch (failure) {
      setError(saveMessage(failure));
    } finally {
      setBusy(false);
    }
  }

  async function logout() {
    setBusy(true);
    try {
      await signOut();
    } finally {
      setBusy(false);
    }
  }

  return (
    <Page eyebrow="Кабинет" title="Профиль">
      <section aria-labelledby="profile-account">
        <div className="block-head">
          <div className="profile-id">
            <span className="profile-avatar" aria-hidden="true">{name[0].toUpperCase()}</span>
            <div>
              <h2 id="profile-account">{name}</h2>
              <p className="meta">{user.email}</p>
            </div>
          </div>
          {!editing && <button type="button" className="small" disabled={busy} onClick={() => setEditing(true)}>Редактировать профиль</button>}
        </div>
        {editing && <form onSubmit={save} aria-label="Редактировать профиль">
          <div className="form-grid">
            <label>Имя <input name="displayName" maxLength={120} defaultValue={user.displayName ?? ''} autoComplete="name" /></label>
            <label>Язык интервью
              <select name="preferredLanguage" defaultValue={user.preferredLanguage ?? 'RUSSIAN'}>
                {languageOptions.map((option) => <option key={option.value} value={option.value}>{option.label}</option>)}
              </select>
            </label>
          </div>
          <div className="actions">
            <button disabled={busy}>Сохранить</button>
            <button type="button" disabled={busy} onClick={() => { setEditing(false); setError(''); }}>Отмена</button>
          </div>
        </form>}
        {busy && <p role="status">Сохраняем…</p>}
        {error && <p role="alert">{error}</p>}
      </section>
      <section aria-labelledby="profile-preferences">
        <h2 id="profile-preferences">Предпочтения</h2>
        <dl className="stats">
          <div><dt>Язык интерфейса</dt><dd>{uiLocaleLabel(user.uiLocale)}</dd></div>
          <div><dt>Язык интервью</dt><dd>{languageLabel(user.preferredLanguage)}</dd></div>
        </dl>
        <p className="meta">История живых и демо-интервью хранится локально на этом устройстве.</p>
        <div className="actions">
          <button type="button" className="danger" disabled={busy} onClick={() => { void logout(); }}>Выйти из аккаунта</button>
        </div>
      </section>
    </Page>
  );
}
