import { useAuth } from '../auth';
import { useDeviceHistory } from '../deviceHistory';
import { Page } from '../Layout';
import { PracticeEntitlement } from '../PricingPanel';
import { Link } from '../router';

function DeviceSessionCount({ userId }: { userId: string }) {
  const { sessions } = useDeviceHistory(userId);
  return <>{sessions.length}</>;
}

export function DashboardPage() {
  const { user } = useAuth();
  const name = user?.displayName || user?.email || '';
  return (
    <Page eyebrow="Кабинет" title={'Привет, ' + name}
      lead="Готова к новому собеседованию? Здесь собраны тренировки, история и раздел компании.">
      <div className="dashboard">
        <section className="feature-card" aria-labelledby="dash-live">
          <p className="step">Твой план роста</p>
          <h2 id="dash-live">Живое интервью с AI-собеседником</h2>
          <p>Говори свободно: интервьюер слушает, отвечает и задаёт уточнения.</p>
          <div className="actions">
            <Link className="button" to="/app/live">Начать живое интервью</Link>
          </div>
        </section>
        <section aria-labelledby="dash-metrics">
          <h2 id="dash-metrics">Коротко</h2>
          <dl className="stats">
            <div><dt>сессий в демо</dt><dd>{user && <DeviceSessionCount userId={user.id} />}</dd></div>
            <div><dt>языка интервью</dt><dd>4</dd></div>
          </dl>
        </section>
        <section aria-labelledby="dash-new">
          <p className="step">Тренировка</p>
          <h2 id="dash-new">Текстовое интервью</h2>
          <p>Выберите специализацию, уровень и язык. Отчёт по ответам увидите только вы.</p>
          <PracticeEntitlement revision="" />
          <Link className="more" to="/app/interviews/new">Начать</Link>
        </section>
        <section aria-labelledby="dash-industries">
          <h2 id="dash-industries">Популярные индустрии</h2>
          <p>Можно выбрать профессию или вставить текст вакансии.</p>
          <ul className="tags"><li>Технологии</li><li>Здоровье</li><li>Продажи</li></ul>
        </section>
        <section aria-labelledby="dash-invite">
          <h2 id="dash-invite">Интервью по приглашению</h2>
          <p>Посмотреть пример от компании.</p>
          <Link className="more" to="/app/demo-invite">Открыть пример</Link>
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
          <Link className="more" to="/app/profile">Профиль</Link>
        </section>
        <section aria-labelledby="dash-demo">
          <h2 id="dash-demo">Демо-режим</h2>
          <p className="meta">
            В live-режиме голос и контекст вакансии передаются Gemini после согласия.
            Видео остаётся на устройстве; оценка пригодности к найму не создаётся.
          </p>
        </section>
      </div>
    </Page>
  );
}
