export type User = {
  id: string;
  email: string;
  displayName: string | null;
  uiLocale: string | null;
  preferredLanguage: string | null;
  admin: boolean;
};

export type Technology = { id: string; name: string; category: string };
type Access = { accessToken: string; user: User };

export class ApiError extends Error {
  constructor(public status: number, public code: string | undefined) {
    super(code ?? 'REQUEST_FAILED');
  }
}

async function request<T>(route: string, init?: RequestInit): Promise<T> {
  const response = await fetch('/api/v1' + route, init);
  if (!response.ok) {
    const body: { code?: string } = await response.json().catch(() => ({}));
    throw new ApiError(response.status, body.code);
  }
  return (response.status === 204 ? undefined : await response.json()) as T;
}

let accessToken: string | undefined;
let refreshing: Promise<Access> | undefined;

async function cookieRequest<T>(route: string): Promise<T> {
  const { token } = await request<{ token: string }>('/auth/csrf');
  return request<T>(route, { method: 'POST', headers: { 'X-CSRF-TOKEN': token } });
}

function refresh(): Promise<Access> {
  refreshing ??= cookieRequest<Access>('/auth/refresh')
    .then((access) => {
      accessToken = access.accessToken;
      return access;
    })
    .catch((error: unknown) => {
      if (error instanceof ApiError && error.status === 401) accessToken = undefined;
      throw error;
    })
    .finally(() => { refreshing = undefined; });
  return refreshing;
}

export async function authorizedRequest<T>(route: string, init?: RequestInit): Promise<T> {
  if (!accessToken) await refresh();
  const send = () => {
    const headers = new Headers(init?.headers);
    headers.set('Authorization', 'Bearer ' + accessToken);
    return request<T>(route, { ...init, headers });
  };
  try {
    return await send();
  } catch (error) {
    if (!(error instanceof ApiError) || error.status !== 401) throw error;
    // A creation request has no idempotency key. Let the user choose whether to retry it.
    if (init?.method === 'POST' && !new Headers(init.headers).has('Idempotency-Key')) {
      await refresh();
      throw error;
    }
    await refresh();
    return send();
  }
}

export function profile(): Promise<User> {
  return authorizedRequest<User>('/me');
}

type Credentials = { email: string; password: string };

function post<T>(route: string, body: object): Promise<T> {
  return request<T>(route, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
}

export async function register(credentials: Credentials, displayName?: string): Promise<void> {
  await post('/auth/register', { ...credentials, displayName });
}

export async function login(credentials: Credentials): Promise<User> {
  const access = await post<Access>('/auth/login', credentials);
  accessToken = access.accessToken;
  return access.user;
}

export async function logout(): Promise<void> {
  await cookieRequest('/auth/logout');
  accessToken = undefined;
}

export function specializations(signal: AbortSignal) {
  return request<{ code: string; name: string }[]>('/catalog/specializations', { signal });
}

export function technologies(specialization: string, q: string, signal: AbortSignal) {
  const params = new URLSearchParams({ specialization, q });
  return request<{ items: Technology[]; total: number }>('/catalog/technologies?' + params, { signal });
}

export function updateProfile(changes: { displayName?: string; preferredLanguage?: string }): Promise<User> {
  return authorizedRequest<User>('/me', {
    method: 'PATCH',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(changes),
  });
}

export type LiveTokenRequest = {
  industry: string;
  profession: string;
  jobDescription: string;
  language: string;
  level: string;
  durationMinutes: number;
};

export type LiveCredential = { token: string; model: string; setup: Record<string, unknown> };

/** Short-lived single-use Gemini Live token. The API key stays on the backend. */
export function createLiveToken(request: LiveTokenRequest): Promise<LiveCredential> {
  return authorizedRequest<LiveCredential>('/live/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(request),
  });
}
