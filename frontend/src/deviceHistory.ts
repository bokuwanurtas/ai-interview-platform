import { useSyncExternalStore } from 'react';

// Same model as the mobile app: finished live and demo sessions are kept only on this device,
// one list per account. Nothing here is sent to the backend.

export type TranscriptEntry = { userText: string; interviewerText: string };

export type DeviceSession = {
  technology: string;
  answered: number;
  skipped: number;
  isCompany: boolean;
  completedAt: string;
  transcript: TranscriptEntry[];
};

const key = (userId: string) => 'interview.history.' + userId;
const listeners = new Set<() => void>();
const cache = new Map<string, DeviceSession[]>();
let lastError = '';

function isEntry(value: unknown): value is TranscriptEntry {
  const item = value as TranscriptEntry;
  return typeof item?.userText === 'string' && typeof item?.interviewerText === 'string';
}

function isSession(value: unknown): value is DeviceSession {
  const item = value as DeviceSession;
  return typeof item?.technology === 'string' && typeof item.answered === 'number'
    && typeof item.skipped === 'number' && typeof item.isCompany === 'boolean'
    && typeof item.completedAt === 'string' && !Number.isNaN(Date.parse(item.completedAt))
    && (item.transcript === undefined || (Array.isArray(item.transcript) && item.transcript.every(isEntry)));
}

function read(userId: string): DeviceSession[] {
  const cached = cache.get(userId);
  if (cached) return cached;
  let sessions: DeviceSession[] = [];
  try {
    const raw = window.localStorage.getItem(key(userId));
    if (raw) {
      const decoded: unknown = JSON.parse(raw);
      if (!Array.isArray(decoded) || !decoded.every(isSession)) throw new Error('History must be a list.');
      sessions = decoded.map((item) => ({ ...item, transcript: item.transcript ?? [] }));
    }
  } catch {
    lastError = 'Не удалось прочитать историю сессий.';
  }
  cache.set(userId, sessions);
  return sessions;
}

export function addDeviceSession(userId: string, session: DeviceSession) {
  const next = [session, ...read(userId)];
  cache.set(userId, next);
  try {
    window.localStorage.setItem(key(userId), JSON.stringify(next));
    lastError = '';
  } catch (error) {
    lastError = 'История не сохранена: ' + (error instanceof Error ? error.message : String(error));
  }
  listeners.forEach((listener) => listener());
}

function subscribe(listener: () => void) {
  listeners.add(listener);
  return () => { listeners.delete(listener); };
}

export function useDeviceHistory(userId: string) {
  const sessions = useSyncExternalStore(subscribe, () => read(userId));
  return { sessions, error: lastError };
}

export function formatDate(iso: string, withYear: boolean) {
  const time = new Date(iso);
  const pad = (value: number) => String(value).padStart(2, '0');
  return pad(time.getDate()) + '.' + pad(time.getMonth() + 1) + (withYear ? '.' + time.getFullYear() : '')
    + ' ' + pad(time.getHours()) + ':' + pad(time.getMinutes());
}
