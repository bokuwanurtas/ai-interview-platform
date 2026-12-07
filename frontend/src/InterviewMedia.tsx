import { useEffect, useRef, useState } from 'react';
import { ChoiceGroup } from './ChoiceGroup';

type Recognition = {
  processLocally: boolean;
  lang: string;
  onresult: ((event: { results: ArrayLike<ArrayLike<{ transcript: string }>> }) => void) | null;
  onerror: (() => void) | null;
  onend: (() => void) | null;
  start(): void;
  stop(): void;
  abort(): void;
};

type LocalOptions = { langs: string[]; processLocally: true };
type RecognitionClass = {
  new(): Recognition;
  available?(options: LocalOptions): Promise<string>;
  install?(options: LocalOptions): Promise<boolean>;
};

const browser = window as Window & {
  SpeechRecognition?: RecognitionClass;
  webkitSpeechRecognition?: RecognitionClass;
};
const locales: Record<string, string> = { ENGLISH: 'en-US', RUSSIAN: 'ru-RU', KAZAKH: 'kk-KZ' };

export function InterviewMedia({ question, language, disabled, onTranscript }: {
  question: string; language: string; disabled: boolean; onTranscript: (text: string) => void;
}) {
  const mixed = language === 'KAZAKH_RUSSIAN_MIXED';
  const [mixedLocale, setMixedLocale] = useState('ru-RU');
  const locale = mixed ? mixedLocale : locales[language] ?? 'ru-RU';
  const [camera, setCamera] = useState(false);
  const [cameraPending, setCameraPending] = useState(false);
  const [listening, setListening] = useState(false);
  const [speaking, setSpeaking] = useState(false);
  const [checking, setChecking] = useState(false);
  const [notice, setNotice] = useState('');
  const video = useRef<HTMLVideoElement>(null);
  const stream = useRef<MediaStream | null>(null);
  const capture = useRef<Recognition | null>(null);
  const timeout = useRef<number | undefined>(undefined);
  const alive = useRef(true);
  const version = useRef(0);
  const utterance = useRef<SpeechSynthesisUtterance | null>(null);

  useEffect(() => {
    alive.current = true;
    return () => {
      alive.current = false;
      stream.current?.getTracks().forEach((track) => track.stop());
    };
  }, []);

  useEffect(() => {
    setListening(false);
    setSpeaking(false);
    setChecking(false);
    return () => {
      version.current++;
      clearTimeout(timeout.current);
      const recognition = capture.current;
      capture.current = null;
      recognition?.abort();
      if (utterance.current) {
        utterance.current = null;
        window.speechSynthesis?.cancel();
      }
    };
  }, [question]);

  useEffect(() => {
    if (!disabled) return;
    version.current++;
    setChecking(false);
    const recognition = capture.current;
    capture.current = null;
    clearTimeout(timeout.current);
    recognition?.abort();
    setListening(false);
    if (utterance.current) {
      utterance.current = null;
      window.speechSynthesis?.cancel();
      setSpeaking(false);
    }
  }, [disabled]);

  async function toggleCamera() {
    if (stream.current) {
      stream.current.getTracks().forEach((track) => track.stop());
      stream.current = null;
      if (video.current) video.current.srcObject = null;
      setCamera(false);
      return;
    }
    setNotice('');
    setCameraPending(true);
    try {
      const input = await navigator.mediaDevices.getUserMedia({ video: true, audio: false });
      if (!alive.current || !video.current) {
        input.getTracks().forEach((track) => track.stop());
        return;
      }
      stream.current = input;
      video.current.srcObject = input;
      setCamera(true);
    } catch {
      if (alive.current) setNotice('Камера недоступна. Интервью можно продолжить.');
    } finally {
      if (alive.current) setCameraPending(false);
    }
  }

  function sayQuestion() {
    const synthesis = window.speechSynthesis;
    const voice = synthesis?.getVoices().find((item) =>
      item.localService && item.lang.toLowerCase().split('-')[0] === locale.split('-')[0]);
    if (!voice) {
      setNotice('Для этого языка не найден локальный голос. Вопрос доступен на экране.');
      return;
    }
    const speech = new SpeechSynthesisUtterance(question);
    speech.lang = locale;
    speech.voice = voice;
    utterance.current = speech;
    setNotice('');
    setSpeaking(true);
    speech.onend = speech.onerror = () => {
      if (utterance.current !== speech) return;
      utterance.current = null;
      setSpeaking(false);
    };
    synthesis.speak(speech);
  }

  async function listen() {
    const Engine = browser.SpeechRecognition ?? browser.webkitSpeechRecognition;
    if (!Engine?.available || !('processLocally' in Engine.prototype)) {
      setNotice('Этот браузер не поддерживает локальное распознавание. Ответ можно напечатать.');
      return;
    }
    const run = ++version.current;
    const isCurrent = () => alive.current && version.current === run;
    const options: LocalOptions = { langs: [locale], processLocally: true };
    setNotice('');
    setChecking(true);
    try {
      const availability = await Engine.available(options);
      if (!isCurrent()) return;
      if (availability !== 'available') {
        setNotice(availability === 'unavailable'
          ? 'Для этого языка нет локального распознавания. Ответ можно напечатать.'
          : 'Установите локальный языковой пакет, затем повторите попытку.');
        return;
      }
      const recognition = new Engine();
      recognition.processLocally = true;
      recognition.lang = locale;
      capture.current = recognition;
      recognition.onresult = (event) => {
        if (capture.current !== recognition) return;
        const text = Array.from(event.results, (result) => result[0]?.transcript ?? '').join(' ').trim();
        if (text) onTranscript(text);
      };
      recognition.onerror = () => {
        if (capture.current === recognition) setNotice('Речь не распознана. Проверьте микрофон или введите ответ текстом.');
      };
      recognition.onend = () => {
        if (capture.current !== recognition) return;
        clearTimeout(timeout.current);
        capture.current = null;
        setListening(false);
      };
      recognition.start();
      timeout.current = window.setTimeout(() => recognition.stop(), 30_000);
      setListening(true);
    } catch {
      if (isCurrent()) {
        capture.current = null;
        setNotice('Микрофон или локальное распознавание недоступны. Ответ можно напечатать.');
      }
    } finally {
      if (isCurrent()) setChecking(false);
    }
  }

  async function install() {
    const Engine = browser.SpeechRecognition ?? browser.webkitSpeechRecognition;
    const run = ++version.current;
    setChecking(true);
    try {
      const ok = await Engine?.install?.({ langs: [locale], processLocally: true });
      if (alive.current && version.current === run) setNotice(ok
        ? 'Локальный пакет готов. Нажмите «Говорить».'
        : 'Локальный пакет недоступен. Ответ можно напечатать.');
    } catch {
      if (alive.current && version.current === run) setNotice('Установить пакет не удалось. Ответ можно напечатать.');
    } finally {
      if (alive.current && version.current === run) setChecking(false);
    }
  }

  const locked = disabled || checking || listening || speaking;
  return <div className="interview-media">
    <video ref={video} hidden={!camera} autoPlay muted playsInline aria-label="Локальное превью камеры" />
    <p className="meta">Камера показывает только локальное превью. Распознанный текст можно проверить перед отправкой.</p>
    {mixed && <ChoiceGroup legend="Язык распознавания и озвучивания" name="recognition-locale" disabled={locked}
      value={mixedLocale} onChange={setMixedLocale}
      options={[{ value: 'ru-RU', label: 'Русский' }, { value: 'kk-KZ', label: 'Қазақша' }]} />}
    <div className="actions">
      <button type="button" disabled={cameraPending} onClick={toggleCamera}>{camera ? 'Выключить камеру' : 'Включить камеру'}</button>
      <button type="button" disabled={locked} onClick={sayQuestion}>Озвучить вопрос</button>
      {listening ? <button type="button" onClick={() => capture.current?.stop()}>Остановить микрофон</button>
        : <button type="button" disabled={locked} onClick={listen}>Говорить</button>}
      {(browser.SpeechRecognition ?? browser.webkitSpeechRecognition)?.install &&
        <button type="button" disabled={locked} onClick={install}>Установить языковой пакет</button>}
    </div>
    {listening && <p role="status">Микрофон слушает…</p>}
    {notice && <p role="status">{notice}</p>}
  </div>;
}
