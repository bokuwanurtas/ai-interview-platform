import { useState } from 'react';
import { AuthForm, useAuth, type AuthMode } from '../auth';
import { InvitationPanel } from '../CorporateInterview';
import { Note, Page } from '../Layout';

export function InvitePage() {
  const { user, checking } = useAuth();
  const [mode, setMode] = useState<AuthMode>('login');
  // Read before InvitationPanel removes the token from the address bar.
  const [hasToken] = useState(() => new URLSearchParams(window.location.hash.slice(1)).has('token'));
  return (
    <Page eyebrow="Приглашение" title="Интервью от компании"
      lead="Проверьте данные вакансии и условия. Ответы этого интервью компания увидит только после вашего согласия."
      aside={hasToken && !checking && !user
        ? <AuthForm mode={mode} onModeChange={setMode} />
        : <Note title="Что увидит компания">
            <p>Только ответы этого интервью. Ваши тренировки, их отчёты и история остаются приватными.</p>
          </Note>}>
      <InvitationPanel signedIn={Boolean(user)} />
    </Page>
  );
}
