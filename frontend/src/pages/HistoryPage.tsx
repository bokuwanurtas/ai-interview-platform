import { Page } from '../Layout';
import { PracticeHistory } from '../PracticeReview';

export function HistoryPage() {
  return (
    <Page eyebrow="Кабинет" title="История интервью" lead="Тренировки и интервью компаний. Откройте сессию, чтобы увидеть отчёт или транскрипт.">
      <PracticeHistory revision="" />
    </Page>
  );
}
