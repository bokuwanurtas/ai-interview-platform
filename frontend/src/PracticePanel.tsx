import { CandidateTranscript } from './CorporateInterview';
import { PracticeEntitlement } from './PricingPanel';
import { PracticeHistory, PracticeReport } from './PracticeReview';
import { InterviewMedia } from './InterviewMedia';
import { useEffect, useRef, useState, type FormEvent } from 'react';
import { ApiError, authorizedRequest, specializations } from './api';

type Session = {
  id: string;
  language: string;
  kind: 'PRACTICE' | 'COMPANY';
  status: 'CREATED' | 'IN_PROGRESS' | 'COMPLETED' | 'EXPIRED' | 'CANCELLED';
  targetQuestions: number;
  answeredCount: number;
  deadlineAt: string | null;
  serverTime: string;
  currentQuestion: { id: string; ordinal: number; text: string; topic: string; technology: string; source: string } | null;
};

const languages = [
  ['RUSSIAN', 'Русский'], ['ENGLISH', 'English'], ['KAZAKH', 'Қазақша'],
  ['KAZAKH_RUSSIAN_MIXED', 'Қазақша + Русский'],
];

function practicePath(id: string) {
  return '/app/interviews/' + id;
}

function initialId() {
  return /^\/app\/interviews\/([0-9a-f-]{36})$/i.exec(window.location.pathname)?.[1];
}

function requestMessage(error: unknown, company = false) {
  if (error instanceof ApiError) {
    if (error.status === 404) return 'Сессия недоступна.';
    if (error.status === 401) return 'Сессия входа истекла. Войдите снова.';
    if (error.code === 'QUOTA_EXHAUSTED') return company ? 'Сейчас интервью недоступно. Свяжитесь с компанией.' : 'Лимит Free на этот месяц исчерпан.';
    if (error.status === 429) return 'Слишком много запросов. Попробуйте через минуту.';
    if (error.code === 'DEADLINE_EXCEEDED') return 'Время интервью истекло.';
    if (error.status === 400 || error.status === 422) return 'Проверьте параметры или текст ответа.';
    if (error.status === 409) return 'Состояние сессии изменилось. Обновите вопрос.';
  }
  return 'Запрос не выполнен. Попробуйте ещё раз.';
}

const readSession = (id: string, signal?: AbortSignal) =>
  authorizedRequest<Session>('/interviews/' + id, { signal });

export function PracticePanel() {
  const [id, setId] = useState(initialId);
  const [session, setSession] = useState<Session>();
  const [categories, setCategories] = useState<{ code: string; name: string }[]>([]);
  const [busy, setBusy] = useState(Boolean(id));
  const [error, setError] = useState('');
  const [answer, setAnswer] = useState('');
  const [remaining, setRemaining] = useState<number | null>(null);
  const actionKeys = useRef(new Map<string, string>());
  const startKey = useRef<string | undefined>(undefined);
  const pendingAnswer = useRef<{ question: string; text: string; key: string } | undefined>(undefined);
  const loadingExisting = id && !session;

  useEffect(() => {
    const controller = new AbortController();
    specializations(controller.signal)
      .then((result) => { if (!controller.signal.aborted) setCategories(result); })
      .catch(() => {});
    return () => controller.abort();
  }, []);

  useEffect(() => {
    const opened = initialId();
    if (!opened) return;
    const controller = new AbortController();
    readSession(opened, controller.signal)
      .then((result) => { if (!controller.signal.aborted) setSession(result); })
      .catch((failure: unknown) => { if (!controller.signal.aborted) setError(requestMessage(failure)); })
      .finally(() => { if (!controller.signal.aborted) setBusy(false); });
    return () => controller.abort();
  }, []);

  useEffect(() => {
    if (session?.status !== 'IN_PROGRESS' || !session.deadlineAt) {
      setRemaining(null);
      return;
    }

    const sessionId = session.id;
    const duration = Date.parse(session.deadlineAt) - Date.parse(session.serverTime);
    const started = performance.now();
    const controller = new AbortController();
    const timer = window.setInterval(tick, 250);
    tick();
    function tick() {
      const seconds = Math.max(0, Math.ceil((duration - (performance.now() - started)) / 1000));
      setRemaining(seconds);
      if (seconds !== 0) return;
      clearInterval(timer);
      readSession(sessionId, controller.signal)
        .then((result) => { if (!controller.signal.aborted) setSession(result); })
        .catch((failure: unknown) => { if (!controller.signal.aborted) setError(requestMessage(failure)); });
    }
    return () => { clearInterval(timer); controller.abort(); };
  }, [session]);

  useEffect(() => {
    if (!answer.trim()) return;
    const confirmNavigation = (event: BeforeUnloadEvent) => { event.preventDefault(); };
    window.addEventListener('beforeunload', confirmNavigation);
    return () => window.removeEventListener('beforeunload', confirmNavigation);
  }, [answer]);

  async function create(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const data = new FormData(event.currentTarget);
    const labels = String(data.get('technologies')).split(',').map((label) => label.trim()).filter(Boolean);
    if (labels.length < 1 || labels.length > 5) {
      setError('Укажите от одной до пяти технологий через запятую.');
      return;
    }

    setBusy(true);
    setError('');
    try {
      const created = await authorizedRequest<Session>('/practice/interviews', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          specialization: data.get('specialization'), technologies: labels.map((label) => ({ label })),
          level: data.get('level'), type: 'TECHNICAL', mode: data.get('mode'), language: data.get('language'),
          questionCount: Number(data.get('questionCount')), durationSeconds: Number(data.get('durationSeconds')),
        }),
      });
      window.history.replaceState(null, '', practicePath(created.id));
      setSession(created);
      setId(created.id);
    } catch (failure) {
      setError(requestMessage(failure));
    } finally {
      setBusy(false);
    }
  }

  async function start() {
    if (!id || busy) return;
    startKey.current ??= crypto.randomUUID();
    setBusy(true);
    setError('');
    try {
      setSession(await authorizedRequest<Session>('/interviews/' + id + '/start', {
        method: 'POST', headers: { 'Idempotency-Key': startKey.current },
      }));
    } catch (failure) {
      setError(requestMessage(failure, session?.kind === 'COMPANY'));
      if (failure instanceof ApiError && failure.status === 409) await update(id);
    } finally {
      setBusy(false);
    }
  }

  async function update(currentId: string) {
    try {
      const next = await readSession(currentId);
      if (next.currentQuestion?.id !== session?.currentQuestion?.id) {
        setAnswer('');
        pendingAnswer.current = undefined;
      }
      setSession(next);
    } catch (failure) {
      setError(requestMessage(failure));
    }
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const question = session?.currentQuestion?.id;
    if (!id || !question || busy || remaining === 0) return;
    if (!answer.trim()) {
      setError('Введите ответ.');
      return;
    }
    if (pendingAnswer.current?.question !== question || pendingAnswer.current?.text !== answer) {
      pendingAnswer.current = { question, text: answer, key: crypto.randomUUID() };
    }
    setBusy(true);
    setError('');
    try {
      await authorizedRequest<Session>('/interviews/' + id + '/answers', {
        method: 'POST',
        headers: { 'Idempotency-Key': pendingAnswer.current.key, 'Content-Type': 'application/json' },
        body: JSON.stringify({ questionId: question, text: answer }),
      });
      await update(id);
    } catch (failure) {
      setError(requestMessage(failure, session?.kind === 'COMPANY'));
      if (failure instanceof ApiError && failure.status === 409) await update(id);
    } finally {
      setBusy(false);
    }
  }

  async function act(action: 'skip' | 'finish' | 'cancel') {
    if (!id || busy) return;
    if (action !== 'skip' && !window.confirm(action === 'finish' ? 'Завершить интервью досрочно?' : 'Отменить интервью?')) return;
    const question = session?.currentQuestion?.id;
    if (action === 'skip' && !question) return;
    const signature = action + ':' + (question ?? '');
    const key = actionKeys.current.get(signature) ?? crypto.randomUUID();
    actionKeys.current.set(signature, key);
    setBusy(true);
    setError('');
    try {
      const body = action === 'skip' ? { questionId: question } : action === 'finish' ? { confirm: true } : undefined;
      await authorizedRequest<Session>('/interviews/' + id + '/' + action, {
        method: 'POST', headers: { 'Idempotency-Key': key, ...(body ? { 'Content-Type': 'application/json' } : {}) },
        body: body ? JSON.stringify(body) : undefined,
      });
      await update(id);
    } catch (failure) {
      setError(requestMessage(failure, session?.kind === 'COMPANY'));
      if (failure instanceof ApiError && failure.status === 409) await update(id);
    } finally {
      setBusy(false);
    }
  }

  async function deletePractice() {
    if (!session || session.kind !== 'PRACTICE' || busy) return;
    if (!window.confirm('Удалить эту приватную сессию и её отчёт? Использованный лимит не восстановится.')) return;
    setBusy(true);
    setError('');
    try {
      await authorizedRequest<void>('/practice/interviews/' + session.id, { method: 'DELETE' });
      reset();
    } catch (failure) {
      setError(requestMessage(failure));
    } finally {
      setBusy(false);
    }
  }

  function reset() {
    setId(undefined);
    setSession(undefined);
    setAnswer('');
    setError('');
    actionKeys.current.clear();
    startKey.current = undefined;
    pendingAnswer.current = undefined;
    window.history.replaceState(null, '', '/app/interviews/new');
  }

  return (
    <>
    <section aria-labelledby="practice-heading">
      <h2 id="practice-heading">{session?.kind === 'COMPANY' ? 'Интервью компании' : 'Тренировочное интервью'}</h2>
      <p>Источник вопросов: {session?.kind === 'COMPANY' ? 'фиксированный шаблон компании' : 'MOCK'}</p>
      {session?.kind !== 'COMPANY' && <PracticeEntitlement revision={(session?.id ?? '') + ':' + (session?.status ?? '')} />}
      {error && <p role="alert">{error}</p>}
      {busy && <p role="status">Выполняем запрос…</p>}
      {loadingExisting && !busy && <button type="button" onClick={() => { void update(id); }}>Загрузить сессию</button>}
      {!id && <form onSubmit={create}>
        <label>Специализация
          <select name="specialization" defaultValue="BACKEND">
            {categories.length === 0 ? <option value="BACKEND">Backend</option>
              : categories.map((category) => <option key={category.code} value={category.code}>{category.name}</option>)}
          </select>
        </label>
        <label>Технологии через запятую <input name="technologies" placeholder="Go, SQL, C++" required /></label>
        <label>Уровень
          <select name="level" defaultValue="JUNIOR">
            <option value="INTERN">Intern</option><option value="JUNIOR">Junior</option>
            <option value="MIDDLE">Middle</option><option value="SENIOR">Senior</option>
          </select>
        </label>
        <label>Язык <select name="language">{languages.map(([value, label]) =>
          <option key={value} value={value}>{label}</option>)}</select></label>
        <label>Режим <select name="mode"><option value="PRACTICE">Практика</option>
          <option value="SIMULATION">Симуляция</option></select></label>
        <label>Количество вопросов <input name="questionCount" type="number" min="1" max="5" defaultValue="5" required /></label>
        <label>Длительность <select name="durationSeconds" defaultValue="900">
          <option value="600">10 минут</option><option value="900">15 минут</option>
        </select></label>
        <button disabled={busy}>Создать сессию</button>
      </form>}
      {session?.status === 'CREATED' && <div className="actions">
        <button type="button" disabled={busy} onClick={start}>Начать интервью</button>
        <button type="button" disabled={busy} onClick={() => { void act('cancel'); }}>Отменить</button>
      </div>}
      {session?.status === 'IN_PROGRESS' && session.currentQuestion && <form onSubmit={submit}>
        <p>Вопрос {session.currentQuestion.ordinal} из {session.targetQuestions} · {session.currentQuestion.topic}</p>
        {remaining !== null && <p>Осталось {Math.floor(remaining / 60)}:{String(remaining % 60).padStart(2, '0')}</p>}
        <p>{session.currentQuestion.text}</p>
        {session.kind !== 'COMPANY' && <InterviewMedia question={session.currentQuestion.text} language={session.language}
          disabled={busy || remaining === 0} onTranscript={(text) =>
            setAnswer((previous) => (previous ? previous + ' ' + text : text).slice(0, 8000))} />}
        <label>Ответ <textarea value={answer} onChange={(event) => setAnswer(event.target.value)}
          rows={5} maxLength={8000} required disabled={busy || remaining === 0} /></label>
        <button disabled={busy || remaining === 0}>Отправить ответ</button>
        <button type="button" disabled={busy || remaining === 0} onClick={() => { void act('skip'); }}>Пропустить</button>
        <button type="button" disabled={busy || remaining === 0} onClick={() => { void act('finish'); }}>Завершить досрочно</button>
        {session.kind !== 'COMPANY' && <button type="button" disabled={busy || remaining === 0} onClick={() => { void act('cancel'); }}>Отменить</button>}
        {id && <button type="button" disabled={busy} onClick={() => { void update(id); }}>Обновить вопрос</button>}
      </form>}
      {session?.status === 'COMPLETED' && <p>Интервью завершено. Ответов сохранено: {session.answeredCount}.</p>}
      {session?.status === 'EXPIRED' && <p>Время интервью истекло. Ответов сохранено: {session.answeredCount}.</p>}
      {session?.kind === 'COMPANY' && ['COMPLETED', 'EXPIRED'].includes(session.status) && <CandidateTranscript key={session.id} id={session.id} />}
      {session?.kind === 'PRACTICE' && ['COMPLETED', 'EXPIRED', 'CANCELLED'].includes(session.status) &&
        <div><PracticeReport key={session.id} id={session.id} />
          <button type="button" disabled={busy} onClick={() => { void deletePractice(); }}>Удалить приватную сессию</button>
        </div>}
      {id && <p><button type="button" disabled={busy} onClick={() => { if (!answer.trim() || window.confirm('Черновик ответа будет потерян. Продолжить?')) reset(); }}>Новая сессия</button></p>}
    </section>
    <PracticeHistory revision={(session?.id ?? '') + ':' + (session?.status ?? '')} />
    </>
  );
}
