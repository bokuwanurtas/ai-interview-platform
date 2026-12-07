import { useEffect, useState } from 'react';
import { authorizedRequest } from './api';
import { ChoiceGroup } from './ChoiceGroup';
import { Link } from './router';

type Report = {
  finishReason: string | null; answeredCount: number; skippedCount: number; gradedCount: number;
  notReachedCount: number; aggregateScore: number | null;
  feedback: { questionId: string; question: string; answer: string }[];
  summary: { nextSteps: string[] } | null;
};

const reasons: Record<string, string> = {
  ALL_QUESTIONS: 'Все вопросы пройдены', EARLY_FINISH: 'Завершено досрочно',
  DEADLINE: 'Время истекло', CANCELLED: 'Сессия отменена',
};

export function PracticeReport({ id }: { id: string }) {
  const [report, setReport] = useState<Report>();
  const [error, setError] = useState(false);
  const [retry, setRetry] = useState(0);

  useEffect(() => {
    const controller = new AbortController();
    authorizedRequest<Report>('/interviews/' + id + '/report', { signal: controller.signal })
      .then((result) => { if (!controller.signal.aborted) setReport(result); })
      .catch(() => { if (!controller.signal.aborted) setError(true); });
    return () => controller.abort();
  }, [id, retry]);

  return <div className="report" aria-labelledby="report-heading">
    <h3 id="report-heading">Приватный отчёт</h3>
    {error ? <><p role="alert">Отчёт недоступен.</p><div className="actions"><button type="button" onClick={() => {
      setError(false);
      setRetry((value) => value + 1);
    }}>Повторить</button></div></>
      : !report ? <p role="status">Загружаем отчёт…</p> : <>
        <p className="meta">{reasons[report.finishReason ?? '']}</p>
        <dl className="stats">
          <div><dt>Ответов</dt><dd>{report.answeredCount}</dd></div>
          <div><dt>Пропущено</dt><dd>{report.skippedCount}</dd></div>
          <div><dt>Без ответа</dt><dd>{report.notReachedCount}</dd></div>
          <div><dt>Оценка</dt><dd>{report.aggregateScore ?? '—'}</dd></div>
        </dl>
        {report.aggregateScore === null && <p className="meta">Оценка недоступна в режиме MOCK.</p>}
        {report.feedback.map((item) => <details key={item.questionId}>
          <summary>{item.question}</summary><p className="practice-answer">{item.answer}</p>
        </details>)}
        {report.summary && <ul>{report.summary.nextSteps.map((step) => <li key={step}>{step}</li>)}</ul>}
      </>}
  </div>;
}

type HistoryItem = { id: string; kind: string; status: string; createdAt: string; technologies: string[] };
const statuses: Record<string, string> = {
  CREATED: 'Черновик', IN_PROGRESS: 'Идёт', COMPLETED: 'Завершено', EXPIRED: 'Время истекло', CANCELLED: 'Отменено',
};
const statusOptions = [{ value: '', label: 'Все' }, ...Object.entries(statuses).map(([value, label]) => ({ value, label }))];
const size = 5;

export function PracticeHistory({ revision }: { revision: string }) {
  const [status, setStatus] = useState('');
  const [tech, setTech] = useState('');
  const [page, setPage] = useState(0);
  const [data, setData] = useState<{ items: HistoryItem[]; total: number }>();
  const [error, setError] = useState(false);

  useEffect(() => {
    const controller = new AbortController();
    setData(undefined);
    setError(false);
    const params = new URLSearchParams({ page: String(page), size: String(size), status, tech });
    authorizedRequest<{ items: HistoryItem[]; total: number }>('/me/interviews?' + params, { signal: controller.signal })
      .then((result) => { if (!controller.signal.aborted) setData(result); })
      .catch(() => { if (!controller.signal.aborted) setError(true); });
    return () => controller.abort();
  }, [revision, status, tech, page]);

  return <section aria-labelledby="history-heading">
    <h2 id="history-heading">Ваши сессии</h2>
    <div className="filters">
      <ChoiceGroup legend="Статус" name="history-status" value={status} options={statusOptions}
        onChange={(value) => { setStatus(value); setPage(0); }} />
      <label>Технология <input type="search" maxLength={60} value={tech} placeholder="Например, SQL"
        onChange={(event) => { setTech(event.target.value); setPage(0); }} /></label>
    </div>
    {error ? <p role="alert">История недоступна.</p> : !data ? <p role="status">Загружаем историю…</p>
      : data.items.length === 0 ? <p className="empty">Сессии не найдены. Измените фильтр или <Link to="/app/interviews/new">начните новое интервью</Link>.</p>
      : <ul className="rows">
        {data.items.map((item) => <li key={item.id}>
          <Link to={'/app/interviews/' + item.id}>{item.technologies.join(', ')}</Link>
          <span className="meta">{(item.kind === 'COMPANY' ? 'Компания' : 'Практика') + ' · ' + statuses[item.status] + ' · ' + new Date(item.createdAt).toLocaleString('ru-RU')}</span>
        </li>)}
      </ul>}
    {data && (page > 0 || data.total > size) && <div className="actions">
      <button type="button" disabled={page === 0} onClick={() => setPage(page - 1)}>Назад</button>
      <button type="button" disabled={(page + 1) * size >= data.total} onClick={() => setPage(page + 1)}>Далее</button>
    </div>}
  </section>;
}
