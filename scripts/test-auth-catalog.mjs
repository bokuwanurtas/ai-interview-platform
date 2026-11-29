import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

const base = new URL(process.argv[2] ?? 'http://127.0.0.1:8080');
assert.ok(['127.0.0.1', 'localhost'].includes(base.hostname), 'Use a local, disposable demo database.');
const origin = process.argv[3] ?? 'http://127.0.0.1:5173';
const email = 'candidate-' + randomUUID() + '@example.test';
const password = ' synthetic password ';
const refreshName = 'refresh_token';

async function call(path, expected, options = {}) {
  const headers = {};
  if (options.origin !== false && options.method === 'POST') headers.Origin = options.origin ?? origin;
  if (options.authorization) headers.Authorization = 'Bearer ' + options.authorization;
  if (options.cookie) headers.Cookie = options.cookie;
  if (options.csrf) headers['X-CSRF-TOKEN'] = options.csrf;
  if (options.body) headers['Content-Type'] = 'application/json';
  const response = await fetch(new URL(path, base), {
    method: options.method,
    headers,
    body: options.body && JSON.stringify(options.body),
    redirect: 'error',
    signal: AbortSignal.timeout(10000),
  });
  const allowed = Array.isArray(expected) ? expected : [expected];
  assert.ok(allowed.includes(response.status), `${path}: ${response.status}, expected ${allowed}`);
  const json = response.status === 204 ? undefined : await response.json();
  if (response.status >= 400) {
    assert.match(response.headers.get('content-type') ?? '', /^application\/problem\+json/);
    assert.equal(json.status, response.status);
    assert.equal(typeof json.code, 'string');
    assert.equal(typeof json.traceId, 'string');
    assert.equal(json.instance, path.split('?')[0]);
  }
  return { status: response.status, json, cookies: response.headers.getSetCookie(), headers: response.headers };
}

function getCookie(response, name) {
  const cookie = response.cookies.find((value) => value.startsWith(name + '='));
  assert.ok(cookie, 'Missing ' + name + ' cookie');
  return cookie;
}

const post = (path, expected, options) => call('/api/v1/auth/' + path, expected, { ...options, method: 'POST' });
const restore = (expected, cookie, csrf, customOrigin) => post('refresh', expected, {
  cookie, csrf, origin: customOrigin,
});

assert.deepEqual((await call('/actuator/health', 200)).json, { status: 'UP' });
await call('/actuator/env', 403);
await call('/api/v1/me', 401);
await post('register', 403, { origin: 'http://untrusted.example.test', body: { email, password } });
await post('register', 400, { body: { email, password, admin: true } });
await post('register', 400, { body: { email, password: 'ж'.repeat(37) } });

const registered = await post('register', 201, {
  body: { email: ' ' + email.toUpperCase() + ' ', password, displayName: 'Synthetic candidate' },
});
assert.equal(registered.json.email, email);
assert.equal(registered.json.admin, false);
assert.equal(registered.headers.get('location'), '/api/v1/me');
await post('register', 409, { body: { email, password } });
const wrong = await post('login', 401, { body: { email, password: password.trim() } });
const missing = await post('login', 401, { body: { email: 'missing-' + email, password } });
assert.equal(wrong.json.code, 'INVALID_CREDENTIALS');
assert.equal(wrong.json.detail, missing.json.detail);

const firstLogin = await post('login', 200, { body: { email, password } });
assert.equal(firstLogin.json.expiresIn, 900);
assert.equal(firstLogin.headers.get('cache-control'), 'no-store');
const firstCookie = getCookie(firstLogin, refreshName);
assert.match(firstCookie, /(?:^|; )HttpOnly(?:;|$)/i);
assert.match(firstCookie, /(?:^|; )SameSite=Lax(?:;|$)/i);
assert.match(firstCookie, /(?:^|; )Path=\/api\/v1\/auth(?:;|$)/i);
const firstBearer = firstLogin.json.accessToken;
const me = await call('/api/v1/me', 200, { authorization: firstBearer });
assert.equal(me.json.id, registered.json.id);
assert.deepEqual(me.json.companyMemberships, []);
await call('/api/v1/me', 401, { authorization: firstBearer + 'x' });
await call('/api/v1/me', 400, { method: 'PATCH', authorization: firstBearer, body: { admin: true } });
const changed = await call('/api/v1/me', 200, {
  method: 'PATCH', authorization: firstBearer,
  body: { displayName: null, uiLocale: 'KZ', preferredLanguage: 'KAZAKH_RUSSIAN_MIXED' },
});
assert.equal(changed.json.displayName, null);
assert.equal(changed.json.uiLocale, 'KZ');
assert.equal(changed.json.preferredLanguage, 'KAZAKH_RUSSIAN_MIXED');

const csrfResponse = await call('/api/v1/auth/csrf', 200);
const csrf = csrfResponse.json.token;
const csrfCookie = getCookie(csrfResponse, 'XSRF-TOKEN').split(';')[0];
const jar = (cookie) => cookie.split(';')[0] + '; ' + csrfCookie;
await restore(403, jar(firstCookie));
await restore(403, jar(firstCookie), csrf, 'http://untrusted.example.test');
await restore(403, jar(firstCookie), csrf, false);
const rotation = await restore(200, jar(firstCookie), csrf);
const secondCookie = getCookie(rotation, refreshName);
assert.notEqual(secondCookie.split(';')[0], firstCookie.split(';')[0]);
await restore(401, jar(firstCookie), csrf);
await restore(401, jar(secondCookie), csrf);

const newLogin = await post('login', 200, { body: { email, password } });
const activeCookie = getCookie(newLogin, refreshName);
const results = await Promise.all([
  restore([200, 401], jar(activeCookie), csrf),
  restore([200, 401], jar(activeCookie), csrf),
]);
assert.deepEqual(results.map((result) => result.status).sort(), [200, 401]);
const winner = results.find((result) => result.status === 200);
await restore(401, jar(getCookie(winner, refreshName)), csrf);

const logoutLogin = await post('login', 200, { body: { email, password } });
const logoutCookie = getCookie(logoutLogin, refreshName);
await post('logout', 403, { cookie: jar(logoutCookie) });
const loggedOut = await post('logout', 204, { cookie: jar(logoutCookie), csrf });
assert.match(getCookie(loggedOut, refreshName), /Max-Age=0/i);
await restore(401, jar(logoutCookie), csrf);
await post('login', 200, { body: { email, password } });
const rateLimited = await post('login', 429, { body: { email, password } });
assert.equal(rateLimited.json.code, 'RATE_LIMITED');
assert.ok(Number(rateLimited.headers.get('retry-after')) > 0);

const specializations = await call('/api/v1/catalog/specializations', 200);
assert.equal(specializations.json.length, 10);
const firstPage = await call('/api/v1/catalog/technologies?page=0&size=2', 200);
const secondPage = await call('/api/v1/catalog/technologies?page=1&size=2', 200);
assert.equal(firstPage.json.total, 6);
assert.equal(firstPage.json.items.length, 2);
assert.ok(secondPage.json.items.every((row) => !firstPage.json.items.some((item) => item.id === row.id)));
const filtered = await call('/api/v1/catalog/technologies?specialization=CS&q=C%2B%2B', 200);
assert.deepEqual(filtered.json.items.map((item) => item.name), ['C++']);
assert.equal((await call('/api/v1/catalog/technologies?q=%25', 200)).json.total, 0);
await call('/api/v1/catalog/technologies?page=-1', 400);
await call('/api/v1/catalog/technologies?size=abc', 400);
console.log('PASS: auth, refresh replay/concurrency, logout, profile and PostgreSQL catalog');
