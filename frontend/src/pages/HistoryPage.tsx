import { useState } from 'react';
import { useAuth } from '../auth';
import { formatDate, useDeviceHistory, type DeviceSession } from '../deviceHistory';
import { Page } from '../Layout';
import { ChatLog } from '../LiveInterview';
import { PracticeHistory } from '../PracticeReview';

const title = (session: DeviceSession) =>
  session.isCompany ? 'Интервью по приглашению' : 'Практика · ' + session.technology;

function DeviceSessionDetail({ session, onBack }: { session: DeviceSession; onBack: () => void }) {
  return (
    <section aria-labelledby="device-detail">
      <p className="step">Разбор интервью</p>
      <h2 id="device-detail">{title(session)}</h2>
      <p className="meta">{formatDate(session.completedAt, true)} · {session.answered} ответов</p>
      <div className="block">
        <p className="meta">
          Транскрипт помогает самостоятельно разобрать ответы. Автоматическая оценка и рекомендации пока не формируются.
        </p>
        {session.transcript.length
          ? <ChatLog messages={session.transcript} />
          : <p>Для этой сессии транскрипт не сохранён.</p>}
      </div>
      <div className="actions">
        <button type="button" onClick={onBack}>Назад к истории</button>
      </div>
    </section>
  );
}

function DeviceHistory({ userId }: { userId: string }) {
  const { sessions, error } = useDeviceHistory(userId);
  const [open, setOpen] = useState<DeviceSession>();
  if (open) return <DeviceSessionDetail session={open} onBack={() => setOpen(undefined)} />;
  return (
    <section aria-labelledby="device-history">
      <h2 id="device-history">Живые и демо-интервью на этом устройстве</h2>
      <p className="meta">Нажмите на интервью, чтобы открыть его транскрипт.</p>
      {error && <p role="alert">{error}</p>}
      {sessions.length === 0
        ? <div className="empty">
            <strong>Пока нет сессий</strong>
            <p>Завершённые демо-интервью появятся здесь. Они хранятся только в этом браузере.</p>
          </div>
        : <ul className="rows">
            {sessions.map((session, index) => (
              <li key={session.completedAt + index}>
                <span>
                  <strong>{title(session)}</strong>
                  <span className="meta"> · {formatDate(session.completedAt, false)} · {session.answered} ответов · {session.skipped} пропущено</span>
                </span>
                <button type="button" className="small" onClick={() => setOpen(session)}>Открыть</button>
              </li>
            ))}
          </ul>}
    </section>
  );
}

export function HistoryPage() {
  const { user } = useAuth();
  return (
    <Page eyebrow="Кабинет" title="История интервью" lead="Тренировки и интервью компаний. Откройте сессию, чтобы увидеть отчёт или транскрипт.">
      {user && <DeviceHistory userId={user.id} />}
      <PracticeHistory revision="" />
    </Page>
  );
}
