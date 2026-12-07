import { useEffect, useRef, useState } from 'react';
import { useLeaveGuard } from './router';

// Web version of the mobile synthetic invitation (InvitationScreen + PracticeFlowScreen).
// Everything stays in the page: no backend calls, no AI, questions come from a fixed MOCK list.

type MockQuestion = { topic: string; text: string };

// The mobile invitation always runs Go, "Қазақша + Русский", 3 questions.
const goQuestions: MockQuestion[] = [
  { topic: 'Каналы', text: 'Go-дағы buffered channel мен unbuffered channel-дың айырмашылығы қандай? Қай жағдайда әрқайсысын қолданасыз?' },
  { topic: 'Параллелизм', text: 'Екі goroutine бір дерекке қатар қол жеткізсе, race condition қалай пайда болады және оны қалай болдырмайсыз?' },
  { topic: 'Обработка ошибок', text: 'Go-да error-ларды қалай өңдейсіз? Қай кезде error-ды жоғарыға қайтарған дұрыс?' },
];

export type DemoResult = { technology: string; answered: number; skipped: number };

export function DemoInvitation({ onAccepted }: { onAccepted: () => void }) {
  const [consent, setConsent] = useState(false);
  return (
    <section aria-labelledby="demo-invite">
      <ul className="tags"><li>СИНТЕТИЧЕСКИЙ ПРИМЕР</li></ul>
      <h2 id="demo-invite">Тебя пригласили на интервью</h2>
      <div className="block">
        <h3>Northstar Tech</h3>
        <p className="meta">Junior Backend Developer</p>
        <ul className="checklist">
          <li>Go · техническое интервью</li>
          <li>До 15 минут</li>
          <li>3 фиксированных вопроса</li>
        </ul>
      </div>
      <div className="block">
        <h3>Перед началом</h3>
        <p>
          В настоящем сервисе компания получает только ответы, отправленные в рамках этого приглашения.
          Личные тренировки и их история остаются приватными.
        </p>
        <label className="check">
          <input type="checkbox" checked={consent} onChange={(event) => setConsent(event.target.checked)} />
          Я согласна пройти интервью и поделиться ответами с компанией.
        </label>
        <div className="actions">
          <button type="button" className="primary" disabled={!consent} onClick={onAccepted}>Принять приглашение</button>
        </div>
        <p className="meta">Демо-вопросы · источник MOCK</p>
      </div>
    </section>
  );
}

export function DemoFlow({ onFinished }: { onFinished: (result: DemoResult) => void }) {
  const [index, setIndex] = useState(0);
  const [answers, setAnswers] = useState<string[]>([]);
  const [skipped, setSkipped] = useState(0);
  const [draft, setDraft] = useState('');
  const [sent, setSent] = useState(false);
  const [notice, setNotice] = useState('');
  const [remaining, setRemaining] = useState(15 * 60);
  const [report, setReport] = useState(false);
  const timer = useRef<number | undefined>(undefined);
  useLeaveGuard(!report ? 'Интервью будет прервано. Продолжить?' : undefined);

  useEffect(() => {
    let left = 15 * 60;
    timer.current = window.setInterval(() => {
      left = Math.max(0, left - 1);
      setRemaining(left);
      if (left === 0) {
        window.clearInterval(timer.current);
        setReport(true);
      }
    }, 1000);
    return () => window.clearInterval(timer.current);
  }, []);

  function showReport() {
    window.clearInterval(timer.current);
    setReport(true);
  }

  function moveForward() {
    if (index + 1 >= goQuestions.length) {
      showReport();
    } else {
      setIndex(index + 1);
      setSent(false);
      setDraft('');
    }
  }

  function submit() {
    if (!draft.trim()) {
      setNotice('Напиши короткий ответ или пропусти вопрос.');
      return;
    }
    setNotice('');
    setAnswers([...answers, draft.trim()]);
    setSent(true);
  }

  if (report) {
    return (
      <section aria-labelledby="demo-report">
        <p className="step">Интервью завершено</p>
        <h2 id="demo-report">Демо-ответ отправлен</h2>
        <p>В реальном сценарии компания увидит только ответы на это интервью.</p>
        <dl className="stats">
          <div><dt>ответов</dt><dd>{answers.length}</dd></div>
          <div><dt>пропущено</dt><dd>{skipped}</dd></div>
        </dl>
        <div className="block">
          <h3>Оценка не выставлена</h3>
          <p>Это локальный прототип: ответы не отправлялись компании и никуда не загружались.</p>
        </div>
        <div className="block">
          <p>Подумай, какие примеры из своего опыта помогут раскрыть ответ подробнее.</p>
        </div>
        <div className="actions">
          <button type="button" className="primary"
            onClick={() => onFinished({ technology: 'Go', answered: answers.length, skipped })}>
            Вернуться в приложение
          </button>
        </div>
      </section>
    );
  }

  const question = goQuestions[index];
  const minutes = String(Math.floor(remaining / 60)).padStart(2, '0');
  const seconds = String(remaining % 60).padStart(2, '0');
  const last = index + 1 === goQuestions.length;
  return (
    <section aria-labelledby="demo-question">
      <div className="block-head">
        <p className="step">Интервью по приглашению · {index + 1}/{goQuestions.length}</p>
        <span className="timer" data-low={remaining <= 60} role="timer">{minutes}:{seconds}</span>
      </div>
      <progress max={goQuestions.length} value={index + 1} aria-label="Прогресс интервью" />
      <div className="question-card">
        <ul className="tags"><li>Go</li><li>{question.topic}</li><li>MOCK</li></ul>
        <p className="meta">Вопрос от компании</p>
        <p className="question-text" id="demo-question">{question.text}</p>
        <label>Ваш ответ
          <textarea value={draft} disabled={sent} onChange={(event) => setDraft(event.target.value)}
            placeholder="Расскажи ход своих мыслей..." />
        </label>
        {notice && <p role="alert">{notice}</p>}
        {sent && <p role="status"><strong>Ответ сохранён в демо.</strong> AI-оценка отключена; текст остаётся только в памяти страницы.</p>}
        <div className="actions">
          {sent
            ? <button type="button" className="primary" onClick={moveForward}>{last ? 'Посмотреть итог' : 'Следующий вопрос'}</button>
            : <>
                <button type="button" className="primary" onClick={submit}>Отправить ответ</button>
                <button type="button" onClick={() => { setSkipped(skipped + 1); moveForward(); }}>Пропустить вопрос</button>
              </>}
          <button type="button" className="danger" onClick={showReport}>Завершить интервью</button>
        </div>
        <p className="meta">Демо-вопросы · источник MOCK</p>
      </div>
    </section>
  );
}
