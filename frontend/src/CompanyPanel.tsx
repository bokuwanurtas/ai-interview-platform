import { CompanyRecruitment } from './CorporateInterview';
import { useEffect, useState, type FormEvent } from 'react';
import { ApiError, authorizedRequest } from './api';
import { ChoiceGroup, languageOptions, levelOptions } from './ChoiceGroup';

type Company = { id: string; name: string; role: string };
type Vacancy = { id: string; title: string; status: 'OPEN' | 'DRAFT' | 'CLOSED'; version: number };
type Template = { id: string; status: string; version: number; questions: { text: string }[] };

function mutation<T>(path: string, body: object, method = 'POST') {
  return authorizedRequest<T>(path, {
    method, headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
  });
}

export function CompanyPanel() {
  const [companies, setCompanies] = useState<Company[]>([]);
  const [companyId, setCompanyId] = useState('');
  const [vacancies, setVacancies] = useState<Vacancy[]>([]);
  const [vacancyId, setVacancyId] = useState('');
  const [templates, setTemplates] = useState<Template[]>([]);
  const [revision, setRevision] = useState(0);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const company = companies.find((item) => item.id === companyId);
  const vacancy = vacancies.find((item) => item.id === vacancyId);
  const path = '/companies/' + companyId;
  const editable = company && company.role !== 'REVIEWER';

  useEffect(() => {
    const controller = new AbortController();
    authorizedRequest<Company[]>('/companies', { signal: controller.signal })
      .then((items) => { if (!controller.signal.aborted) setCompanies(items); })
      .catch(() => { if (!controller.signal.aborted) setError('Список компаний недоступен.'); });
    return () => controller.abort();
  }, [revision]);

  useEffect(() => {
    if (!companyId) return;
    const controller = new AbortController();
    authorizedRequest<{ items: Vacancy[] }>(path + '/vacancies', { signal: controller.signal })
      .then(({ items }) => { if (!controller.signal.aborted) setVacancies(items); })
      .catch(() => { if (!controller.signal.aborted) setError('Список вакансий недоступен.'); });
    return () => controller.abort();
  }, [companyId, path, revision]);

  useEffect(() => {
    if (!editable || !vacancyId) return;
    const controller = new AbortController();
    authorizedRequest<Template[]>(path + '/vacancies/' + vacancyId + '/templates', { signal: controller.signal })
      .then((items) => { if (!controller.signal.aborted) setTemplates(items); })
      .catch(() => { if (!controller.signal.aborted) setError('Шаблоны недоступны.'); });
    return () => controller.abort();
  }, [editable, vacancyId, path, revision]);

  async function run(action: () => Promise<unknown>) {
    setBusy(true);
    setError('');
    try {
      await action();
      setRevision((value) => value + 1);
    } catch (failure) {
      setError(failure instanceof ApiError && failure.status === 409
        ? 'Данные изменились. Список обновлён.' : 'Запрос не выполнен. Проверьте данные формы.');
      setRevision((value) => value + 1);
    } finally {
      setBusy(false);
    }
  }

  function createCompany(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const data = new FormData(form);
    void run(async () => {
      const created = await mutation<Company>('/companies', { name: data.get('name') });
      setVacancyId('');
      setVacancies([]);
      setTemplates([]);
      setCompanies((items) => [...items, created]);
      setCompanyId(created.id);
      form.reset();
    });
  }

  function createVacancy(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const data = new FormData(form);
    const labels = String(data.get('technologies')).split(',').map((label) => label.trim()).filter(Boolean);
    void run(async () => {
      const created = await mutation<Vacancy>(path + '/vacancies', { title: data.get('title'),
        description: data.get('description'), level: data.get('level'), technologies: labels.map((label) => ({ label })) });
      setTemplates([]);
      setVacancies((items) => [created, ...items]);
      setVacancyId(created.id);
      form.reset();
    });
  }

  function createTemplate(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = event.currentTarget;
    const data = new FormData(form);
    const questions = String(data.get('questions')).split(/\r?\n/).map((text) => text.trim()).filter(Boolean);
    void run(async () => {
      await mutation(path + '/vacancies/' + vacancyId + '/templates', { language: data.get('language'),
        durationSeconds: 900, policyVersion: 'demo-v1', questions: questions.map((text) => ({ text, topic: 'Technical' })) });
      form.reset();
    });
  }

  return <>
    {error && <p role="alert">{error}</p>}

    <section aria-labelledby="company-heading">
      <p className="step">Шаг 1</p>
      <h2 id="company-heading">Компания</h2>
      <label>Рабочая компания <select value={companyId} disabled={busy} onChange={(event) => {
        setCompanyId(event.target.value); setVacancyId(''); setVacancies([]); setTemplates([]);
      }}><option value="">Выберите компанию</option>
        {companies.map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}
      </select></label>
      <form className="inline-form" onSubmit={createCompany}>
        <label>Или создайте новую <input name="name" required maxLength={120} placeholder="Название компании" /></label>
        <button disabled={busy}>Создать компанию</button>
      </form>
    </section>

    {company && <section aria-labelledby="vacancy-heading">
      <p className="step">Шаг 2</p>
      <h2 id="vacancy-heading">Вакансия</h2>
      <div className="inline-form">
        <label>Текущая вакансия <select value={vacancyId} disabled={busy} onChange={(event) => {
          setVacancyId(event.target.value); setTemplates([]);
        }}><option value="">Выберите вакансию</option>
          {vacancies.map((item) => <option key={item.id} value={item.id}>{item.title}</option>)}
        </select></label>
        {editable && vacancy && <button type="button" disabled={busy} onClick={() => { void run(() => mutation(
          path + '/vacancies/' + vacancy.id, { version: vacancy.version, status: vacancy.status === 'OPEN' ? 'CLOSED' : 'OPEN' }, 'PATCH')); }}>
          {vacancy.status === 'OPEN' ? 'Закрыть вакансию' : 'Открыть вакансию'}
        </button>}
      </div>
      {editable && <details className="disclosure">
        <summary>Новая вакансия</summary>
        <form onSubmit={createVacancy}>
          <label>Название вакансии <input name="title" required maxLength={160} /></label>
          <label>Описание <textarea name="description" required maxLength={10000} /></label>
          <ChoiceGroup legend="Уровень" name="level" defaultValue="JUNIOR" options={levelOptions} />
          <label>Технологии через запятую <input name="technologies" required placeholder="Java, PostgreSQL" /></label>
          <div className="actions"><button disabled={busy}>Создать вакансию</button></div>
        </form>
      </details>}
    </section>}

    {editable && vacancy && <section aria-labelledby="template-heading">
      <p className="step">Шаг 3</p>
      <h2 id="template-heading">Шаблон вопросов</h2>
      <form onSubmit={createTemplate}>
        <label>Фиксированные вопросы (1–5, по одному на строку) <textarea name="questions" required rows={5} /></label>
        <ChoiceGroup legend="Язык шаблона" name="language" defaultValue="RUSSIAN" options={languageOptions} />
        <div className="actions"><button disabled={busy}>Сохранить шаблон</button></div>
      </form>
      {templates.length > 0 && <ul className="rows">{templates.map((item) => <li key={item.id}>
        <span>{item.questions[0]?.text}</span>
        <span className="row-end">
          <span className={item.status === 'PUBLISHED' ? 'badge badge-success' : 'badge'}>
            {item.status === 'PUBLISHED' ? 'Опубликован' : 'Черновик'}
          </span>
          {item.status === 'DRAFT' && <button type="button" className="small" disabled={busy} onClick={() => {
            void run(() => mutation(path + '/templates/' + item.id + '/publish', { version: item.version }));
          }}>Опубликовать</button>}
        </span>
      </li>)}</ul>}
    </section>}

    {company && <section aria-labelledby="recruitment-heading">
      <p className="step">Шаг {editable ? 4 : 3}</p>
      <h2 id="recruitment-heading">Приглашения и транскрипты</h2>
      <CompanyRecruitment key={companyId + ':' + vacancyId} companyId={companyId}
        vacancyId={vacancyId} canIssue={Boolean(editable)}
        templateIds={vacancy?.status === 'OPEN' ? templates.filter((item) => item.status === 'PUBLISHED').map((item) => item.id) : []} />
    </section>}
  </>;
}
