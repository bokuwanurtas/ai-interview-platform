import { useEffect, useState } from 'react';
import { useAuth } from '../auth';
import { CatalogPanel } from '../CatalogPanel';
import { usePageTitle } from '../Layout';
import { Link } from '../router';

type Health = 'checking' | 'up' | 'not-ready' | 'down';

const healthText: Record<Health, string> = {
  checking: 'Проверяем подключение…',
  up: 'Сервер и база данных доступны',
  'not-ready': 'Сервер не готов',
  down: 'Сервер недоступен',
};

const interviewLanguages = [
  { code: 'EN', name: 'English' },
  { code: 'RU', name: 'Русский' },
  { code: 'KK', name: 'Қазақша' },
  { code: 'KK·RU', name: 'Аралас / смешанный' },
];

const steps = [
  {
    title: 'Тренировка',
    text: 'Выберите специализацию, уровень, язык и до пяти технологий. Ответьте текстом или голосом, затем откройте приватный разбор.',
  },
  {
    title: 'Приглашение компании',
    text: 'Компания присылает ссылку на интервью по своей вакансии. Ответы уходят ей только после вашего согласия.',
  },
  {
    title: 'Решение за людьми',
    text: 'Рекрутер читает транскрипт и оставляет заметки. Платформа не ставит кандидатам оценок и не сортирует их.',
  },
];

function useHealth() {
  const [health, setHealth] = useState<Health>('checking');
  useEffect(() => {
    const controller = new AbortController();
    fetch('/actuator/health', { signal: controller.signal })
      .then(async (response) => {
        if (!response.ok) throw new Error('Health request failed');
        const result: { status?: string } = await response.json();
        setHealth(result.status === 'UP' ? 'up' : 'not-ready');
      })
      .catch(() => { if (!controller.signal.aborted) setHealth('down'); });
    return () => controller.abort();
  }, []);
  return health;
}

function HeroArt() {
  // Decorative only: layered frames and a large quotation mark, no external images.
  return (
    <svg className="hero-art" viewBox="0 0 320 240" aria-hidden="true" focusable="false">
      <rect x="44" y="20" width="220" height="190" fill="none" stroke="currentColor" strokeWidth="1" />
      <rect x="64" y="40" width="236" height="180" className="hero-art-fill" />
      <line x1="20" y1="232" x2="300" y2="232" className="hero-art-gold" strokeWidth="3" />
      <text x="88" y="190" className="hero-art-quote">“</text>
    </svg>
  );
}

export function HomePage() {
  usePageTitle('Главная');
  const health = useHealth();
  const { user } = useAuth();

  return (
    <>
      <section className="hero container" aria-labelledby="hero-heading">
        <div className="hero-copy">
          <p className="eyebrow">Практика · Интервью · Разбор</p>
          <h1 id="hero-heading">
            Собеседование, к&nbsp;которому <em>можно подготовиться</em>
          </h1>
          <p className="lead">
            Тренировочные IT-интервью на четырёх языках с приватным разбором ответов.
            Компании проводят интервью по приглашению, а решение принимают люди.
          </p>
          <div className="actions">
            <Link className="button" to="/app/interviews/new">Начать тренировку</Link>
            <Link className="button ghost" to={user ? '/app' : '/register'}>{user ? 'Мой кабинет' : 'Создать аккаунт'}</Link>
          </div>
          <p className="health" role="status" data-state={health}>{healthText[health]}</p>
        </div>
        <aside className="hero-aside" aria-label="Языки интервью">
          <HeroArt />
          <ol className="language-list">
            {interviewLanguages.map((language) => (
              <li key={language.code}>
                <span className="mono">{language.code}</span>
                {language.name}
              </li>
            ))}
          </ol>
          <p className="hero-note">Результаты тренировок видите только вы. Работодатель их не получает.</p>
        </aside>
      </section>

      <section className="steps container" aria-labelledby="steps-heading">
        <h2 id="steps-heading" className="section-title">Как устроена платформа</h2>
        <ol className="steps-list">
          {steps.map((step) => (
            <li key={step.title}>
              <h3>{step.title}</h3>
              <p>{step.text}</p>
            </li>
          ))}
        </ol>
      </section>

      <div className="container home-catalog">
        <CatalogPanel />
      </div>
    </>
  );
}
