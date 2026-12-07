import { useState } from 'react';
import { useAuth } from '../auth';
import { DemoFlow, DemoInvitation } from '../DemoInvitation';
import { addDeviceSession } from '../deviceHistory';
import { Note, Page } from '../Layout';
import { navigate } from '../router';

export function DemoInvitePage() {
  const { user } = useAuth();
  const [accepted, setAccepted] = useState(false);
  if (!user) return null;
  const userId = user.id;

  return (
    <Page eyebrow="Приглашение" title={accepted ? 'Интервью по приглашению' : 'Приглашение'}
      aside={<Note title="Демо-режим">
        <p>
          В live-режиме голос и контекст вакансии передаются Gemini после согласия.
          Видео остаётся на устройстве; оценка пригодности к найму не создаётся.
        </p>
      </Note>}>
      {accepted
        ? <DemoFlow onFinished={(result) => {
            addDeviceSession(userId, { ...result, isCompany: true, completedAt: new Date().toISOString(), transcript: [] });
            navigate('/app/history');
          }} />
        : <DemoInvitation onAccepted={() => setAccepted(true)} />}
    </Page>
  );
}
