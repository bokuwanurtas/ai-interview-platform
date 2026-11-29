import { useEffect, useRef, useState, type FormEvent } from 'react';
import { authorizedRequest } from './api';

type Preview = { companyName: string; vacancyTitle: string; durationSeconds: number; policyVersion: string;
  consentText: string; expiresAt: string };
type Turn = { questionId: string; question: string; status: string; answer: string | null };

export function InvitationPanel({ signedIn }: { signedIn: boolean }) {
  const [token] = useState(() => location.pathname === '/invite'
    ? new URLSearchParams(location.hash.slice(1)).get('token') : null);
  const [preview, setPreview] = useState<Preview>();
  const [error, setError] = useState('');
  const [consent, setConsent] = useState(false);
  const [busy, setBusy] = useState(false);
  const key = useRef<string | undefined>(undefined);

  useEffect(() => {
    if (!token) return;
    history.replaceState(null, '', '/invite');
    const controller = new AbortController();
    fetch('/api/v1/invitations/preview', {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ token }), signal: controller.signal,
    }).then(async (response) => {
      if (!response.ok) throw new Error();
      const result: Preview = await response.json();
      if (!controller.signal.aborted) setPreview(result);
    }).catch(() => { if (!controller.signal.aborted) setError('Приглашение недоступно.'); });
    return () => controller.abort();
  }, [token]);

  if (!token) return location.pathname === '/invite'
    ? <section><h2>Приглашение</h2><p>Откройте исходную ссылку из сообщения.</p></section> : null;

  async function accept() {
    if (!preview || !token || !signedIn || !consent) return;
    key.current ??= crypto.randomUUID();
    setBusy(true);
    setError('');
    try {
      const { sessionId } = await authorizedRequest<{ sessionId: string }>('/invitations/accept', {
        method: 'POST', headers: { 'Content-Type': 'application/json', 'Idempotency-Key': key.current },
        body: JSON.stringify({ token, policyVersion: preview.policyVersion, consent }),
      });
      location.replace('/app/interviews/' + sessionId);
    } catch {
      setError('Приглашение не удалось принять. Проверьте срок действия и аккаунт.');
      setBusy(false);
    }
  }

  return <section aria-labelledby="invite-heading">
    <h2 id="invite-heading">Приглашение</h2>
    {error && <p role="alert">{error}</p>}
    {!preview && !error && <p role="status">Загружаем приглашение…</p>}
    {preview && <>
      <p>{preview.companyName} · {preview.vacancyTitle} · {Math.ceil(preview.durationSeconds / 60)} мин.</p>
      <p>Действительно до {new Date(preview.expiresAt).toLocaleString('ru-RU')}.</p>
      <p>{preview.consentText}</p>
      {!signedIn && <p>Войдите или зарегистрируйтесь, чтобы принять приглашение.</p>}
      <label><input type="checkbox" checked={consent} onChange={(event) => setConsent(event.target.checked)} />
        Согласен передать компании ответы этого интервью
      </label>
      <button type="button" disabled={busy || !signedIn || !consent} onClick={accept}>Принять приглашение</button>
    </>}
  </section>;
}

function Transcript({ turns }: { turns: Turn[] }) {
  return turns.length === 0 ? <p>Ответов нет.</p> : <ol>{turns.map((turn) => <li key={turn.questionId}>
    <p>{turn.question}</p><p className="practice-answer">{turn.status === 'SKIPPED' ? 'Пропущен' : turn.answer}</p>
  </li>)}</ol>;
}

export function CandidateTranscript({ id }: { id: string }) {
  const [turns, setTurns] = useState<Turn[]>();
  const [error, setError] = useState(false);
  useEffect(() => {
    const controller = new AbortController();
    authorizedRequest<{ transcript: Turn[] }>('/interviews/' + id + '/transcript', { signal: controller.signal })
      .then(({ transcript }) => { if (!controller.signal.aborted) setTurns(transcript); })
      .catch(() => { if (!controller.signal.aborted) setError(true); });
    return () => controller.abort();
  }, [id]);
  return <div><h3>Ваш отправленный транскрипт</h3>
    {error ? <p role="alert">Транскрипт недоступен.</p> : turns ? <Transcript turns={turns} /> : <p>Загружаем…</p>}</div>;
}

type Invite = { id: string; status: string; expiresAt: string };
type Submission = { id: string; status: string; answeredCount: number; reviewedAt: string | null };
type Review = Submission & { transcript: Turn[]; notes: { id: string; note: string }[] };

function post<T>(path: string, body?: object) {
  return authorizedRequest<T>(path, { method: 'POST', headers: body ? { 'Content-Type': 'application/json' } : undefined,
    body: body ? JSON.stringify(body) : undefined });
}

export function CompanyRecruitment({ companyId, vacancyId, templateIds, canIssue }: {
  companyId: string; vacancyId: string; templateIds: string[]; canIssue: boolean;
}) {
  const path = '/companies/' + companyId;
  const [url, setUrl] = useState('');
  const [template, setTemplate] = useState('');
  const [revision, setRevision] = useState(0);
  const [invites, setInvites] = useState<Invite[]>([]);
  const [submissions, setSubmissions] = useState<Submission[]>([]);
  const [review, setReview] = useState<Review>();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');

  useEffect(() => {
    const controller = new AbortController();
    const request = { signal: controller.signal };
    if (canIssue) authorizedRequest<{ items: Invite[] }>(path + '/invitations', request)
      .then(({ items }) => { if (!controller.signal.aborted) setInvites(items); })
      .catch(() => { if (!controller.signal.aborted) setError('Приглашения недоступны.'); });
    const filter = vacancyId ? '?vacancyId=' + vacancyId : '';
    authorizedRequest<{ items: Submission[] }>(path + '/submissions' + filter, request)
      .then(({ items }) => { if (!controller.signal.aborted) setSubmissions(items); })
      .catch(() => { if (!controller.signal.aborted) setError('Список транскриптов недоступен.'); });
    return () => controller.abort();
  }, [path, vacancyId, revision, canIssue]);

  async function perform(action: () => Promise<unknown>) {
    setBusy(true);
    setError('');
    try { await action(); setRevision((value) => value + 1); }
    catch { setError('Действие недоступно. Обновите список и проверьте статус.'); }
    finally { setBusy(false); }
  }

  function issue() {
    if (!vacancyId || !templateIds.includes(template)) return;
    void perform(async () => {
      const { token } = await post<{ token: string }>(path + '/invitations', { vacancyId, templateId: template });
      setUrl(location.origin + '/invite#token=' + encodeURIComponent(token));
    });
  }

  const open = async (id: string) => setReview(await authorizedRequest<Review>(path + '/submissions/' + id));
  function saveNote(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!review) return;
    const form = event.currentTarget;
    const note = new FormData(form).get('note');
    const id = review.id;
    void perform(async () => {
      await post(path + '/submissions/' + id + '/notes', { note });
      form.reset();
      await open(id);
    });
  }

  return <div>
    {error && <p role="alert">{error}</p>}
    {canIssue && <>
      <h3>Приглашения</h3>
      {vacancyId && templateIds.length > 0 && <>
        <label>Опубликованный шаблон <select value={template} onChange={(event) => setTemplate(event.target.value)}>
          <option value="">Выберите шаблон</option>
          {templateIds.map((id, index) => <option value={id} key={id}>Шаблон {index + 1}</option>)}
        </select></label>
        <button type="button" disabled={busy || !templateIds.includes(template)} onClick={issue}>Создать ссылку</button>
      </>}
      {url && <label>Ссылка для тестового кандидата <input readOnly value={url} onFocus={(event) => event.target.select()} /></label>}
      {invites.length > 0 && <ul>{invites.map((item) => <li key={item.id}>
        {item.status} · {new Date(item.expiresAt).toLocaleString('ru-RU')}{' '}
        {['ISSUED', 'ACCEPTED'].includes(item.status) && <button type="button" disabled={busy} onClick={() => {
          void perform(() => post(path + '/invitations/' + item.id + '/revoke'));
        }}>Отозвать</button>}
      </li>)}</ul>}
    </>}
    <h3>Отправленные интервью</h3>
    <button type="button" onClick={() => setRevision((value) => value + 1)}>Обновить список</button>
    {submissions.length > 0 ? <ul>{submissions.map((item) => <li key={item.id}>
      <button type="button" disabled={busy} onClick={() => { void perform(() => open(item.id)); }}>
        Транскрипт {item.id.slice(0, 8)} · ответов {item.answeredCount}
      </button> {item.reviewedAt ? 'Проверено' : ''}
    </li>)}</ul> : <p>Отправленных интервью пока нет.</p>}
    {review && <>
      <Transcript turns={review.transcript} />
      <ul>{review.notes.map((note) => <li key={note.id}>{note.note}</li>)}</ul>
      <form onSubmit={saveNote}><label>Заметка рекрутера <textarea name="note" required maxLength={4000} /></label>
        <button disabled={busy}>Сохранить заметку</button></form>
      <button type="button" disabled={busy || Boolean(review.reviewedAt)} onClick={() => {
        const id = review.id;
        void perform(async () => { await post(path + '/submissions/' + id + '/review'); await open(id); });
      }}>Отметить проверенным</button>
    </>}
  </div>;
}
