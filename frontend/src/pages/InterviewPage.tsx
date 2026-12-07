import { useAuth } from '../auth';
import { Note, Page } from '../Layout';
import { PracticePanel } from '../PracticePanel';

export function InterviewPage({ isNew, routeKey }: { isNew: boolean; routeKey: number }) {
  const { user } = useAuth();
  return (
    <Page eyebrow="Интервью" title={isNew ? 'Новое интервью' : 'Интервью'}
      lead={isNew ? 'Настройте параметры. Вопросы появятся после старта, таймер идёт на сервере.' : undefined}
      aside={<Note title="Как это работает">
        <ul className="checklist">
          <li>Ответ сохраняется после нажатия «Отправить ответ».</li>
          <li>Камера и распознавание речи работают локально в браузере.</li>
          <li>Отчёт по тренировке приватный, его можно удалить.</li>
        </ul>
      </Note>}>
      {user && <PracticePanel key={user.id + ':' + routeKey} />}
    </Page>
  );
}
