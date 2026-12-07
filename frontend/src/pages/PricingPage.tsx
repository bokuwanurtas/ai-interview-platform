import { Note, Page } from '../Layout';
import { PricingPanel } from '../PricingPanel';

export function PricingPage() {
  return (
    <Page eyebrow="Тарифы" title="Сколько стоит практика"
      lead="Цены указаны в тенге за месяц. Статус показывает, можно ли подключить тариф сейчас."
      aside={<Note title="Что входит в лимит">
        <p>Лимит считает тренировочные сессии за месяц, удаление сессии его не возвращает. Интервью по приглашению компании в личный лимит не входят.</p>
      </Note>}>
      <PricingPanel />
    </Page>
  );
}
