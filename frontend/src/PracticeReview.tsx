import { useEffect, useState } from 'react';
import { authorizedRequest } from './api';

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

  return <div aria-labelledby="report-heading">
    <h3 id="report-heading">Приватный отчёт</h3>
    {error ? <><p role="alert">Отчёт недоступен.</p><button type="button" onClick={() => {
      setError(false);
      setRetry((value) => value + 1);
    }}>Повторить</button></>
      : !report ? <p role="status">Загружаем отчёт…</p> : <>
        <p>{reasons[report.finishReason ?? '']}</p>
        <p>Ответов: {report.answeredCount} · Пропущено: {report.skippedCount} · Без ответа: {report.notReachedCount}</p>
        <p>{report.aggregateScore === null ? 'Оценка недоступна в режиме MOCK.' : 'Оценка: ' + report.aggregateScore}</p>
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
    <h2 id="history-heading">История интервью</h2>
    <label>Статус <select value={status} onChange={(event) => { setStatus(event.target.value); setPage(0); }}>
      <option value="">Все статусы</option>
      {Object.entries(statuses).map(([value, label]) => <option key={value} value={value}>{label}</option>)}
    </select></label>
    <label>Технология <input type="search" maxLength={60} value={tech}
      onChange={(event) => { setTech(event.target.value); setPage(0); }} /></label>
    {error ? <p role="alert">История недоступна.</p> : !data ? <p role="status">Загружаем историю…</p>
      : data.items.length === 0 ? <p>Сессии не найдены.</p> : <ul>
        {data.items.map((item) => <li key={item.id}>
          <a href={'/app/interviews/' + item.id}>{item.technologies.join(', ')}</a>
          {(item.kind === 'COMPANY' ? ' · Компания' : ' · Практика') + ' · ' + statuses[item.status] + ' · ' + new Date(item.createdAt).toLocaleString('ru-RU')}
        </li>)}
      </ul>}
    {data && (page > 0 || data.total > size) && <div className="actions">
      <button disabled={page === 0} onClick={() => setPage(page - 1)}>Назад</button>
      <button disabled={(page + 1) * size >= data.total} onClick={() => setPage(page + 1)}>Далее</button>
    </div>}
  </section>;
}
