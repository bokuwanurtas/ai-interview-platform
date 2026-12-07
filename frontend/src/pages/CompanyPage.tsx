import { useAuth } from '../auth';
import { CompanyPanel } from '../CompanyPanel';
import { Note, Page } from '../Layout';

export function CompanyPage() {
  const { user } = useAuth();
  return (
    <Page eyebrow="Для компаний" title="Рабочее пространство компании"
      lead="Вакансии, фиксированные вопросы и приглашения. Транскрипты читают и отмечают люди."
      aside={<Note title="Границы доступа">
        <ul className="checklist">
          <li>Компания видит только интервью по своим приглашениям.</li>
          <li>Тренировки кандидатов и их отчёты недоступны.</li>
          <li>Платформа не ставит оценок и не ранжирует кандидатов.</li>
        </ul>
      </Note>}>
      {user && <CompanyPanel key={user.id} />}
    </Page>
  );
}
