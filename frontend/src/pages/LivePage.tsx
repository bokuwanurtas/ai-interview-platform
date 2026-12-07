import { useState } from 'react';
import { useAuth } from '../auth';
import { addDeviceSession } from '../deviceHistory';
import { Note, Page } from '../Layout';
import { LiveRoom, LiveSetup, type LiveConfig } from '../LiveInterview';
import { navigate } from '../router';

export function LivePage() {
  const { user } = useAuth();
  const [config, setConfig] = useState<LiveConfig>();
  if (!user) return null;
  const userId = user.id;

  return (
    <Page eyebrow="Тренировка" title={config ? 'Живое интервью' : 'Настройка интервью'}
      lead="Подключись к AI-интервьюеру: он задаёт вопросы вслух и уточняет ответы в живом диалоге. Выбери профессию или вставь требования вакансии."
      aside={<Note title="Как это работает">
        <ul className="checklist">
          <li><strong>Живой голосовой диалог.</strong> Интервьюер слушает и задаёт уточняющие вопросы.</li>
          <li><strong>Несколько индустрий.</strong> IT, медицина, финансы, продажи и другие.</li>
          <li><strong>Понятные ограничения.</strong> Камера локально; голос — только после согласия.</li>
        </ul>
      </Note>}>
      {config
        ? <LiveRoom config={config}
            onSave={(transcript) => addDeviceSession(userId, {
              technology: config.profession,
              answered: transcript.filter((entry) => entry.userText).length,
              skipped: 0,
              isCompany: false,
              completedAt: new Date().toISOString(),
              transcript,
            })}
            onDone={() => navigate('/app/history')} />
        : <LiveSetup initialLanguage={user.preferredLanguage ?? 'RUSSIAN'} onStart={setConfig} />}
    </Page>
  );
}
