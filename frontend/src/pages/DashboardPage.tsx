import { useAuth } from '../auth';
import { Page } from '../Layout';
import { PracticeEntitlement } from '../PricingPanel';
import { Link } from '../router';

export function DashboardPage() {
  const { user } = useAuth();
  return (
    <Page eyebrow="Кабинет" title={'Здравствуйте' + (user?.displayName ? ', ' + user.displayName : '')}
      lead="Здесь собраны тренировки, история и раздел компании.">
      <div className="dashboard">
        <section className="feature-card" aria-labelledby="dash-new">
          <p className="step">Тренировка</p>
          <h2 id="dash-new">Новое интервью</h2>
          <p>Выберите специализацию, уровень и язык. Отчёт по ответам увидите только вы.</p>
          <PracticeEntitlement revision="" />
          <div className="actions">
            <Link className="button" to="/app/interviews/new">Начать</Link>
          </div>
        </section>
        <section aria-labelledby="dash-history">
          <h2 id="dash-history">История</h2>
          <p>Все сессии с фильтром по статусу и технологии.</p>
          <Link className="more" to="/app/history">Открыть историю</Link>
        </section>
        <section aria-labelledby="dash-company">
          <h2 id="dash-company">Компания</h2>
          <p>Вакансии, шаблоны вопросов, приглашения и транскрипты.</p>
          <Link className="more" to="/companies">Перейти в раздел</Link>
        </section>
        <section aria-labelledby="dash-account">
          <h2 id="dash-account">Аккаунт</h2>
          <dl className="stats">
            <div><dt>Почта</dt><dd>{user?.email}</dd></div>
          </dl>
        </section>
      </div>
    </Page>
  );
}
