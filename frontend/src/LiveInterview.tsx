import { useEffect, useRef, useState, type FormEvent } from 'react';
import { ApiError, createLiveToken, type LiveTokenRequest } from './api';
import { ChoiceGroup, levelOptions } from './ChoiceGroup';
import type { TranscriptEntry } from './deviceHistory';
import { LiveError, Microphone, Player, fromBase64 } from './liveAudio';
import { useLeaveGuard } from './router';

// Web version of the mobile live interview (mobile/lib/live_interview.dart):
// setup -> room with local camera preview, Gemini Live voice dialog and transcript -> summary.

export type LiveConfig = LiveTokenRequest;

export const professionOptions: Record<string, string[]> = {
  'IT и технологии': ['Backend-разработчик', 'Frontend-разработчик', 'QA-инженер', 'Data Analyst', 'DevOps-инженер', 'Мобильный разработчик'],
  'Здравоохранение': ['Врач общей практики', 'Медсестра / медбрат', 'Фармацевт', 'Медицинский регистратор'],
  'Финансы и бухгалтерия': ['Бухгалтер', 'Финансовый аналитик', 'Банковский специалист', 'Аудитор'],
  'Продажи и маркетинг': ['Менеджер по продажам', 'Маркетолог', 'Менеджер по работе с клиентами', 'Специалист по рекламе'],
  'Образование': ['Преподаватель', 'Методист', 'Куратор обучения', 'Репетитор'],
  'Инженерия и производство': ['Инженер-проектировщик', 'Инженер по качеству', 'Мастер производства', 'Инженер по эксплуатации'],
  'HR и рекрутинг': ['Рекрутер', 'HR-специалист', 'Специалист по обучению персонала'],
  'Клиентский сервис': ['Специалист поддержки', 'Руководитель контакт-центра', 'Менеджер клиентского опыта'],
  'Логистика': ['Логист', 'Специалист по закупкам', 'Менеджер склада'],
};

const industries = Object.keys(professionOptions);

const liveLanguageOptions = [
  { value: 'RUSSIAN', label: 'Русский' }, { value: 'KAZAKH', label: 'Қазақша' },
  { value: 'KAZAKH_RUSSIAN_MIXED', label: 'Қазақша + Русский' }, { value: 'ENGLISH', label: 'English' },
];

const liveSocket = 'wss://generativelanguage.googleapis.com/ws/'
  + 'google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContentConstrained';

export function LiveSetup({ initialLanguage, onStart }: {
  initialLanguage: string; onStart: (config: LiveConfig) => void;
}) {
  const [industry, setIndustry] = useState(industries[0]);
  const [profession, setProfession] = useState(professionOptions[industries[0]][0]);
  const [jobDescription, setJobDescription] = useState('');
  const [language, setLanguage] = useState(initialLanguage);
  const [level, setLevel] = useState('JUNIOR');
  const [duration, setDuration] = useState(15);
  const [consent, setConsent] = useState(false);

  function submit(event: FormEvent) {
    event.preventDefault();
    if (!consent) return;
    onStart({ industry, profession, jobDescription: jobDescription.trim(), language, level, durationMinutes: duration });
  }

  return (
    <section aria-labelledby="live-setup">
      <h2 id="live-setup">О чём поговорим?</h2>
      <p>AI проведёт устное интервью и сможет задавать уточняющие вопросы по ходу разговора.</p>
      <form onSubmit={submit}>
        <div className="form-grid">
          <label>1. Индустрия
            <select value={industry} onChange={(event) => {
              setIndustry(event.target.value);
              setProfession(professionOptions[event.target.value][0]);
            }}>
              {industries.map((item) => <option key={item}>{item}</option>)}
            </select>
          </label>
          <label>2. Профессия
            <select value={profession} onChange={(event) => setProfession(event.target.value)}>
              {professionOptions[industry].map((item) => <option key={item}>{item}</option>)}
            </select>
          </label>
          <label className="form-grid-full">Требования из вакансии (необязательно)
            <span className="meta">Скопируй навыки или описание вакансии и вставь сюда. Ничего с сайтов автоматически не собираем.</span>
            <textarea value={jobDescription} maxLength={8000} onChange={(event) => setJobDescription(event.target.value)}
              placeholder="Например: опыт работы с клиентами, CRM, переговоры..." />
            <span className="meta">{jobDescription.length}/8000</span>
          </label>
        </div>
        <ChoiceGroup legend="Язык разговора" name="live-language" options={liveLanguageOptions}
          value={language} onChange={setLanguage} />
        <div className="form-grid">
          <label>Уровень
            <select value={level} onChange={(event) => setLevel(event.target.value)}>
              {levelOptions.map((item) => <option key={item.value} value={item.value}>{item.label}</option>)}
            </select>
          </label>
          <label>Время
            <select value={duration} onChange={(event) => setDuration(Number(event.target.value))}>
              {[10, 15, 20].map((minutes) => <option key={minutes} value={minutes}>{minutes} минут</option>)}
            </select>
          </label>
        </div>
        <p className="consent-text">
          Для живого диалога голос и текст вакансии передаются Gemini Live.
          Бесплатный тариф может использовать данные для улучшения сервиса.
          Камера показывает локальное превью и не отправляет видео.
          Используй только синтетические данные; не вставляй персональные или конфиденциальные сведения.
        </p>
        <label className="check">
          <input type="checkbox" checked={consent} onChange={(event) => setConsent(event.target.checked)} />
          Я согласен(на) отправить голос и выбранный текст вакансии в Gemini для демо-интервью.
        </label>
        <div className="actions">
          <button disabled={!consent}>Перейти в комнату интервью</button>
        </div>
      </form>
    </section>
  );
}

function tokenMessage(error: unknown) {
  if (!(error instanceof ApiError)) return 'Не удаётся подключиться к backend. Запустите локальный сервер.';
  if (error.status === 401) return 'Сессия входа истекла. Войдите снова.';
  if (error.status === 403) return 'Backend запретил запрос (403). Проверьте права доступа.';
  if (error.status === 429) return 'Слишком много попыток. Подождите минуту.';
  if (error.code === 'LIVE_AI_NOT_CONFIGURED') return 'На backend не задан GEMINI_API_KEY.';
  if (error.code === 'LIVE_AI_PROVIDER_UNAVAILABLE') return 'Gemini Live временно недоступен. Повторите попытку позже.';
  if (error.status === 503) return 'Live-интервью пока не настроено на backend.';
  if (error.status >= 500) return 'Ошибка backend. Попробуйте ещё раз.';
  return 'Запрос отклонён backend (HTTP ' + error.status + ').';
}

function closeMessage(event: CloseEvent) {
  const reason = event.reason.trim();
  const code = event.code || 'неизвестен';
  return 'Gemini Live закрыл соединение (' + (reason ? 'код ' + code + ': ' + reason : 'код ' + code) + ').';
}

function mergeTranscript(current: string, next: string) {
  const text = next.trim();
  if (!text) return current;
  if (text.startsWith(current)) return text;
  return current ? current + ' ' + text : text;
}

type Phase = 'idle' | 'connecting' | 'connected' | 'ended';
const speakingStatus = 'Интервьюер говорит · микрофон временно приостановлен';

export function LiveRoom({ config, onSave, onDone }: {
  config: LiveConfig;
  onSave: (transcript: TranscriptEntry[]) => void;
  onDone: () => void;
}) {
  const [phase, setPhase] = useState<Phase>('idle');
  const [status, setStatus] = useState('Готово к подключению');
  const [error, setError] = useState('');
  const [cameraStatus, setCameraStatus] = useState<string | null>(null);
  const [cameraFound, setCameraFound] = useState(false);
  const [cameraOn, setCameraOn] = useState(false);
  const [micOn, setMicOn] = useState(true);
  const [speaking, setSpeaking] = useState(false);
  const [remaining, setRemaining] = useState(config.durationMinutes * 60);
  const [chatOpen, setChatOpen] = useState(false);
  const [, setRevision] = useState(0);
  const video = useRef<HTMLVideoElement>(null);
  const camera = useRef<MediaStream | null>(null);
  const socket = useRef<WebSocket | null>(null);
  const microphone = useRef<Microphone | null>(null);
  const player = useRef<Player | null>(null);
  const setupWaiter = useRef<{ resolve: () => void; reject: (error: Error) => void } | undefined>(undefined);
  const tick = useRef<number | undefined>(undefined);
  const resumeTimer = useRef<number | undefined>(undefined);
  const live = useRef({
    messages: [] as TranscriptEntry[], userDraft: '', aiDraft: '', remaining: config.durationMinutes * 60,
    speaking: false, turnComplete: false, drained: false, micOn: true,
    connected: false, everConnected: false, ended: false, saved: false, alive: true,
  });
  const state = live.current;
  useLeaveGuard(phase === 'connected' ? 'Завершить интервью? Диалог завершится. Транскрипт останется только на этом экране.' : undefined);

  const refresh = () => setRevision((value) => value + 1);

  useEffect(() => {
    let active = true;
    state.alive = true;
    if (!navigator.mediaDevices?.getUserMedia) {
      setCameraStatus('Камера не найдена.');
    } else {
      navigator.mediaDevices.getUserMedia({ video: { facingMode: 'user' }, audio: false })
        .then((stream) => {
          if (!active) {
            stream.getTracks().forEach((track) => track.stop());
            return;
          }
          camera.current = stream;
          if (video.current) video.current.srcObject = stream;
          setCameraFound(true);
          setCameraOn(true);
          setCameraStatus(null);
        })
        .catch((failure: unknown) => {
          if (!active) return;
          setCameraOn(false);
          setCameraStatus(failure instanceof DOMException && failure.name === 'NotFoundError'
            ? 'Камера не найдена.'
            : 'Нет доступа к камере. Проверьте разрешение в настройках браузера.');
        });
    }
    return () => {
      active = false;
      state.alive = false;
      // Leaving the page ends a started interview and keeps its transcript, like the mobile back button.
      if (state.everConnected) finish();
      closeConnection();
      stopCamera();
    };
  }, []);

  function stopCamera() {
    camera.current?.getTracks().forEach((track) => track.stop());
    camera.current = null;
  }

  function transcript(): TranscriptEntry[] {
    return state.messages.map((message) => ({ ...message }));
  }

  function commitDrafts() {
    if (!state.userDraft && !state.aiDraft) return;
    state.messages.push({ userText: state.userDraft.trim(), interviewerText: state.aiDraft.trim() });
    state.userDraft = '';
    state.aiDraft = '';
  }

  /** Ends the dialog once and stores the transcript once. Safe to call during unmount. */
  function finish() {
    if (state.ended) return;
    state.ended = true;
    window.clearInterval(tick.current);
    window.clearTimeout(resumeTimer.current);
    commitDrafts();
    closeConnection();
    stopCamera();
    if (!state.saved) {
      state.saved = true;
      onSave(transcript());
    }
  }

  function endInterview() {
    finish();
    if (!state.alive) return;
    setCameraOn(false);
    setSpeaking(false);
    setPhase('ended');
    setStatus('Интервью завершено');
  }

  function closeConnection() {
    window.clearInterval(tick.current);
    window.clearTimeout(resumeTimer.current);
    state.connected = false;
    state.speaking = false;
    state.turnComplete = false;
    state.drained = false;
    microphone.current?.stop();
    microphone.current = null;
    const ws = socket.current;
    socket.current = null;
    if (ws) {
      ws.onopen = ws.onmessage = ws.onerror = ws.onclose = null;
      ws.close();
    }
    player.current?.close();
    player.current = null;
  }

  function showSocketError(message: string) {
    const waiter = setupWaiter.current;
    setupWaiter.current = undefined;
    waiter?.reject(new LiveError(message));
    if (state.ended) return;
    closeConnection();
    if (!state.alive) return;
    setSpeaking(false);
    setPhase('idle');
    setStatus('Связь прервана');
    setError(message);
  }

  function sendAudio(data: string) {
    const ws = socket.current;
    if (!ws || ws.readyState !== WebSocket.OPEN || !state.micOn || state.speaking) return;
    ws.send(JSON.stringify({ realtimeInput: { audio: { mimeType: 'audio/pcm;rate=16000', data } } }));
  }

  function resumeMicrophoneAfterPlayback() {
    if (!state.speaking || !state.turnComplete || !state.drained) return;
    window.clearTimeout(resumeTimer.current);
    resumeTimer.current = window.setTimeout(() => {
      if (!state.turnComplete || !state.drained) return;
      state.speaking = false;
      state.turnComplete = false;
      state.drained = false;
      if (!state.alive) return;
      setSpeaking(false);
      if (state.connected) setStatus('Интервьюер слушает');
    }, 400);
  }

  function onPlaybackDrained() {
    if (!state.speaking) return;
    state.drained = true;
    resumeMicrophoneAfterPlayback();
  }

  function queueAudio(bytes: Uint8Array) {
    if (bytes.byteLength < 2 || !player.current) return;
    window.clearTimeout(resumeTimer.current);
    state.speaking = true;
    state.turnComplete = false;
    state.drained = false;
    setSpeaking(true);
    setStatus(speakingStatus);
    try {
      player.current.play(bytes);
    } catch {
      state.speaking = false;
      setSpeaking(false);
      setError('Не удалось воспроизвести ответ AI.');
      setStatus('Интервьюер слушает');
    }
  }

  function handleServerMessage(raw: unknown) {
    let decoded: Record<string, unknown>;
    try {
      const text = typeof raw === 'string' ? raw : new TextDecoder().decode(raw as ArrayBuffer);
      const parsed: unknown = JSON.parse(text);
      if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) throw new Error();
      decoded = parsed as Record<string, unknown>;
    } catch {
      showSocketError('Gemini Live вернул некорректное сообщение.');
      return;
    }
    if ('setupComplete' in decoded) {
      const waiter = setupWaiter.current;
      setupWaiter.current = undefined;
      waiter?.resolve();
      return;
    }
    const providerError = decoded.error as { message?: unknown } | undefined;
    if (providerError && typeof providerError === 'object') {
      const message = typeof providerError.message === 'string' && providerError.message
        ? 'Gemini Live: ' + providerError.message.slice(0, 240)
        : 'Gemini Live отклонил подключение.';
      showSocketError(message);
      return;
    }
    const content = decoded.serverContent as Record<string, unknown> | undefined;
    if (!content || typeof content !== 'object') return;

    const input = content.inputTranscription as { text?: unknown } | undefined;
    if (typeof input?.text === 'string') state.userDraft = mergeTranscript(state.userDraft, input.text);
    const output = content.outputTranscription as { text?: unknown } | undefined;
    if (typeof output?.text === 'string') state.aiDraft = mergeTranscript(state.aiDraft, output.text);
    const parts = (content.modelTurn as { parts?: unknown } | undefined)?.parts;
    if (Array.isArray(parts)) {
      for (const part of parts) {
        const inline = (part as { inlineData?: { mimeType?: unknown; data?: unknown } })?.inlineData;
        if (typeof inline?.mimeType === 'string' && inline.mimeType.startsWith('audio/pcm') && typeof inline.data === 'string') {
          queueAudio(fromBase64(inline.data));
        }
      }
    }
    if (content.turnComplete === true) {
      commitDrafts();
      state.turnComplete = true;
      resumeMicrophoneAfterPlayback();
    }
    refresh();
    if (state.connected) setStatus(state.speaking ? speakingStatus : 'Интервьюер слушает');
  }

  async function connect() {
    setPhase('connecting');
    setError('');
    setStatus('Подключаем интервьюера…');
    // Created inside the click so the browser allows sound playback.
    const output = new Player(onPlaybackDrained);
    player.current = output;
    try {
      let credential;
      try {
        credential = await createLiveToken(config);
      } catch (failure) {
        throw new LiveError(tokenMessage(failure));
      }
      if (typeof credential?.token !== 'string' || !credential.token || typeof credential.model !== 'string'
        || typeof credential.setup !== 'object' || credential.setup === null) {
        throw new LiveError('Backend вернул некорректный Live-токен.');
      }
      if (!state.alive) return;
      const ws = new WebSocket(liveSocket + '?access_token=' + encodeURIComponent(credential.token));
      ws.binaryType = 'arraybuffer';
      socket.current = ws;
      await new Promise<void>((resolve, reject) => {
        const timer = window.setTimeout(() => reject(new LiveError('Gemini Live не ответил вовремя. Попробуйте ещё раз.')), 15_000);
        ws.onopen = () => { window.clearTimeout(timer); resolve(); };
        ws.onerror = () => { window.clearTimeout(timer); reject(new LiveError('Не удалось установить Live-сессию.')); };
        ws.onclose = (event) => { window.clearTimeout(timer); reject(new LiveError(closeMessage(event))); };
      });
      const setupDone = new Promise<void>((resolve, reject) => { setupWaiter.current = { resolve, reject }; });
      ws.onmessage = (event) => handleServerMessage(event.data);
      ws.onerror = () => showSocketError('Связь с Gemini Live прервалась.');
      ws.onclose = (event) => { if (!state.ended) showSocketError(closeMessage(event)); };
      ws.send(JSON.stringify(credential.setup));
      let setupTimer: number | undefined;
      try {
        await Promise.race([setupDone, new Promise<never>((_, reject) => {
          setupTimer = window.setTimeout(() => reject(new LiveError('Gemini Live не ответил вовремя. Попробуйте ещё раз.')), 20_000);
        })]);
      } finally {
        window.clearTimeout(setupTimer);
      }
      await output.resume();
      state.micOn = true;
      microphone.current = await Microphone.start(sendAudio);
      if (!state.alive || socket.current !== ws) return;
      ws.send(JSON.stringify({
        clientContent: {
          turns: [{ role: 'user', parts: [{ text: 'Начни интервью сейчас: поприветствуй кандидата и задай первый естественный вопрос.' }] }],
          turnComplete: true,
        },
      }));
      tick.current = window.setInterval(() => {
        if (!state.alive || state.ended) return;
        if (state.remaining <= 1) {
          state.remaining = 0;
          setRemaining(0);
          endInterview();
        } else {
          state.remaining--;
          setRemaining(state.remaining);
        }
      }, 1000);
      state.connected = true;
      state.everConnected = true;
      setMicOn(true);
      setPhase('connected');
      setStatus('Интервьюер слушает');
    } catch (failure) {
      setupWaiter.current = undefined;
      closeConnection();
      if (!state.alive) return;
      setPhase('idle');
      setStatus('Не удалось подключиться');
      setError(failure instanceof LiveError
        ? failure.message
        : 'Проверьте backend, доступ к микрофону и настройки Gemini Live.');
    }
  }

  async function toggleMicrophone() {
    if (!state.connected) return;
    if (state.micOn) {
      microphone.current?.stop();
      microphone.current = null;
      state.micOn = false;
      setMicOn(false);
      return;
    }
    try {
      microphone.current = await Microphone.start(sendAudio);
      state.micOn = true;
      setMicOn(true);
    } catch (failure) {
      setError(failure instanceof LiveError ? failure.message : 'Не удалось получить аудио с микрофона.');
    }
  }

  function toggleCamera() {
    const stream = camera.current;
    if (!stream) {
      setError(cameraStatus ?? 'Камера недоступна; интервью продолжится без видео.');
      return;
    }
    const next = !cameraOn;
    stream.getVideoTracks().forEach((track) => { track.enabled = next; });
    setCameraOn(next);
  }

  const minutes = String(Math.floor(remaining / 60)).padStart(2, '0');
  const seconds = String(remaining % 60).padStart(2, '0');
  const hasDrafts = Boolean(state.userDraft || state.aiDraft);

  if (phase === 'ended') {
    return (
      <section aria-labelledby="live-summary" className="live-summary">
        <h2 id="live-summary">Разговор завершён</h2>
        <p>Это демо не выставляет баллы и не оценивает пригодность к найму. Диалог не сохранён на сервере.</p>
        <div className="block">
          <h3>Транскрипт этого запуска</h3>
          {state.messages.length
            ? <ChatLog messages={state.messages} />
            : <p className="meta">Транскрипт не получен или был пустым.</p>}
        </div>
        <div className="actions">
          <button onClick={onDone}>Вернуться в приложение</button>
        </div>
      </section>
    );
  }

  const connected = phase === 'connected';
  return (
    <section aria-labelledby="live-room" className="live-room">
      <div className="block-head">
        <h2 id="live-room">Живое интервью</h2>
        {connected && <span className="timer" data-low={remaining <= 60} role="timer">{minutes}:{seconds}</span>}
      </div>
      <div className="live-tiles">
        <div className="live-tile">
          <video ref={video} hidden={!cameraFound || !cameraOn} autoPlay muted playsInline aria-label="Локальное превью камеры" />
          {(!cameraFound || !cameraOn) && <div className="live-tile-placeholder">
            <span className="live-avatar" aria-hidden="true">●</span>
            <strong>Ваше видео</strong>
            <span>{cameraStatus ?? (cameraFound ? 'Камера выключена' : 'Ищем камеру…')}</span>
          </div>}
          <span className="live-tile-label">
            {!cameraFound ? 'Вы · камера недоступна' : cameraOn ? 'Вы · видео не отправляется' : 'Вы · камера выключена'}
          </span>
        </div>
        <div className="live-tile" data-speaking={speaking}>
          <div className="live-tile-placeholder">
            <span className="live-avatar" aria-hidden="true">{speaking ? '〰' : 'AI'}</span>
            <strong>AI-интервьюер</strong>
            <span>{speaking ? 'Говорит' : 'Без видео'}</span>
          </div>
          <span className="live-tile-label">AI-интервьюер</span>
        </div>
      </div>
      <p className="live-status" data-on={connected || speaking} role="status">
        <span>{status}</span><span className="meta">Gemini Live</span>
      </p>
      {error && <p role="alert">{error}</p>}
      {cameraStatus && <p className="meta">{cameraStatus}</p>}
      {!connected && phase !== 'connecting' && <div className="block">
        <h3>{config.profession} · {config.industry}</h3>
        <p className="meta">Камера остаётся на устройстве. После подключения голос передаётся Gemini Live.</p>
      </div>}
      {chatOpen && connected && <div className="block live-chat" aria-live="polite">
        <div className="block-head">
          <h3>Чат интервью</h3>
          <button type="button" className="small" onClick={() => setChatOpen(false)}>Закрыть</button>
        </div>
        {state.messages.length || hasDrafts
          ? <ChatLog messages={state.messages} userDraft={state.userDraft} aiDraft={state.aiDraft} />
          : <p className="meta">Здесь появятся реплики интервьюера и ваши ответы.</p>}
      </div>}
      <div className="actions live-controls">
        {connected ? <>
          <button type="button" aria-pressed={micOn} onClick={() => { void toggleMicrophone(); }}>
            {!micOn ? 'Микрофон выкл.' : speaking ? 'Микрофон · пауза' : 'Микрофон'}
          </button>
          <button type="button" aria-pressed={cameraOn} onClick={toggleCamera}>Камера</button>
          <button type="button" aria-pressed={chatOpen} onClick={() => setChatOpen(!chatOpen)}>Чат</button>
          <button type="button" className="danger" onClick={onDone}>Завершить</button>
        </> : <>
          <button disabled={phase === 'connecting'} onClick={() => { void connect(); }}>
            {phase === 'connecting' ? 'Подключаемся…' : 'Подключиться'}
          </button>
          <button type="button" disabled={phase === 'connecting'} onClick={onDone}>Выйти</button>
        </>}
      </div>
    </section>
  );
}

export function ChatLog({ messages, userDraft = '', aiDraft = '' }: {
  messages: TranscriptEntry[]; userDraft?: string; aiDraft?: string;
}) {
  const bubbles: { key: string; who: 'ai' | 'user'; text: string; draft?: boolean }[] = [];
  messages.forEach((message, index) => {
    if (message.interviewerText) bubbles.push({ key: index + 'a', who: 'ai', text: message.interviewerText });
    if (message.userText) bubbles.push({ key: index + 'u', who: 'user', text: message.userText });
  });
  if (userDraft) bubbles.push({ key: 'draft-u', who: 'user', text: userDraft, draft: true });
  if (aiDraft) bubbles.push({ key: 'draft-a', who: 'ai', text: aiDraft, draft: true });
  return (
    <ol className="chat-log">
      {bubbles.map((bubble) => (
        <li key={bubble.key} data-who={bubble.who}>
          <span className="chat-label">{bubble.who === 'ai' ? 'AI-интервьюер' : 'Вы'}</span>
          <p>{bubble.text}</p>
          {bubble.draft && <span className="chat-label">Сейчас</span>}
        </li>
      ))}
    </ol>
  );
}
