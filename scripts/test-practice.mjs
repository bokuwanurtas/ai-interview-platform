import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';

const base = new URL(process.argv[2] ?? 'http://127.0.0.1:58083');
assert.ok(['127.0.0.1', 'localhost'].includes(base.hostname), 'Use a disposable local test database');
const origin = 'http://127.0.0.1:5173';

async function call(path, expected, { method = 'GET', token, body, key } = {}) {
  const headers = { Origin: origin };
  if (token) headers.Authorization = 'Bearer ' + token;
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  if (key) headers['Idempotency-Key'] = key;
  const response = await fetch(new URL(path, base), {
    method, headers, body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(10000), redirect: 'error',
  });
  const data = await response.json();
  assert.ok((Array.isArray(expected) ? expected : [expected]).includes(response.status), method + ' ' + path + ': ' + (data.code ?? response.status));
  if (response.status >= 400) {
    assert.match(response.headers.get('content-type') ?? '', /^application\/problem\+json/);
    assert.equal(data.status, response.status);
    assert.equal(typeof data.code, 'string');
  }
  return { httpStatus: response.status, data, location: response.headers.get('location') };
}

async function account() {
  const body = { email: 'practice-' + randomUUID() + '@example.test', password: 'synthetic practice password' };
  await call('/api/v1/auth/register', 201, { method: 'POST', body });
  return (await call('/api/v1/auth/login', 200, { method: 'POST', body })).data.accessToken;
}

const owner = await account();
const other = await account();
const config = {
  specialization: 'BACKEND', technologies: [{ label: '  Go  ' }, { label: 'go' }, { label: 'C++' }],
  type: 'TECHNICAL', level: 'JUNIOR', language: 'KAZAKH_RUSSIAN_MIXED', mode: 'PRACTICE',
  questionCount: 2, durationSeconds: 600,
};
const create = (token, options = {}) => call('/api/v1/practice/interviews', 201,
  { method: 'POST', token, body: { ...config, ...options } });
const start = (path, token, key, expected = 200) => call(path + '/start', expected, { method: 'POST', token, key });
const answer = (path, token, key, questionId, text, expected = 202) =>
  call(path + '/answers', expected, { method: 'POST', token, key, body: { questionId, text } });

await call('/api/v1/practice/interviews', 401, { method: 'POST', body: config });
for (const options of [{ durationSeconds: 30 }, { questionCount: 0 }, { technologies: [{ label: 'Go\n' }] },
  { technologies: [{ label: '𐐀'.repeat(61) }] }]) {
  await call('/api/v1/practice/interviews', 400, { method: 'POST', token: owner, body: { ...config, ...options } });
}

const created = await create(owner);
const path = created.location;
assert.equal(path, '/api/v1/interviews/' + created.data.id);
assert.equal(created.data.status, 'CREATED');
assert.equal(created.data.currentQuestion, null);
assert.equal(created.data.deadlineAt, null);
await call(path, 401);
await call(path, 404, { token: other });
await start(path, other, randomUUID(), 404);
await start(path, owner, undefined, 400);

const startKey = randomUUID();
const [started, startingAgain] = await Promise.all([start(path, owner, startKey), start(path, owner, startKey)]);
assert.equal(started.data.status, 'IN_PROGRESS');
assert.equal(started.data.currentQuestion.id, startingAgain.data.currentQuestion.id);
assert.equal(started.data.deadlineAt, startingAgain.data.deadlineAt);
assert.equal(started.data.currentQuestion.source, 'MOCK');
assert.equal(started.data.currentQuestion.technology, 'Go');
assert.match(started.data.currentQuestion.text, /тапсырма/);

const question = started.data.currentQuestion.id;
await answer(path, other, randomUUID(), question, 'Synthetic unauthorized answer.', 404);
await answer(path, owner, randomUUID(), question, '\t \u00a0', 400);
const key = randomUUID();
const text = '  Synthetic answer with punctuation.\nSecond line.  ';
const responses = await Promise.all([answer(path, owner, key, question, text), answer(path, owner, key, question, text)]);
for (const { data } of responses) {
  assert.equal(data.answeredCount, 1);
  assert.equal(data.currentQuestion, null);
  assert.equal(data.lastFeedback, null);
}
assert.equal((await answer(path, owner, key, question, 'Different reply.', 409)).data.code, 'IDEMPOTENCY_CONFLICT');
assert.equal((await answer(path, owner, randomUUID(), question, 'Different reply.', 409)).data.code, 'ANSWER_CONFLICT');

const resumed = await call(path, 200, { token: owner });
assert.equal(resumed.data.deadlineAt, started.data.deadlineAt);
assert.equal(resumed.data.answeredCount, 1);
assert.equal(resumed.data.currentQuestion.ordinal, 2);
assert.equal(resumed.data.currentQuestion.technology, 'C++');
const done = await answer(path, owner, randomUUID(), resumed.data.currentQuestion.id, 'Second synthetic answer.');
assert.equal(done.data.status, 'COMPLETED');
assert.equal(done.data.answeredCount, 2);

for (const [language, expected] of [['ENGLISH', /Describe/], ['RUSSIAN', /Опишите/], ['KAZAKH', /технологиясын/]]) {
  const languageOwner = language === 'KAZAKH' ? other : owner;
  const item = await create(languageOwner, { language, mode: 'SIMULATION',
    technologies: [{ label: 'Node.js' }], questionCount: 1 });
  const session = await start(item.location, languageOwner, randomUUID());
  assert.match(session.data.currentQuestion.text, expected);
  assert.match(session.data.currentQuestion.text, /Node\.js/);
  assert.equal(session.data.lastFeedback, null);
}

if (process.argv.includes('--compose-deadline')) {
  assert.equal(base.origin, 'http://127.0.0.1:58083');
  const timing = await create(other);
  const active = await start(timing.location, other, randomUUID());
  assert.match(timing.data.id, /^[a-f0-9-]{36}$/);
  const sql = "UPDATE interviews SET started_at = now() - interval '11 minutes', "
    + "deadline_at = now() - interval '1 minute' WHERE id = '" + timing.data.id + "';";
  const psql = spawnSync('docker', ['compose', '--env-file', '.env.example', '-p', 'ai-interview-day3-test',
    'exec', '-T', 'postgres', 'psql', '-U', 'interview', '-d', 'interview', '-v', 'ON_ERROR_STOP=1', '-c', sql],
  { encoding: 'utf8' });
  assert.equal(psql.status, 0, 'Isolated test DB did not accept the deadline fixture');
  assert.match(psql.stdout, /UPDATE 1/);
  const rejected = await answer(timing.location, other, randomUUID(), active.data.currentQuestion.id, 'Late reply.', 409);
  assert.equal(rejected.data.code, 'DEADLINE_EXCEEDED');
  const expired = await call(timing.location, 200, { token: other });
  assert.equal(expired.data.status, 'EXPIRED');
  assert.equal(expired.data.answeredCount, 0);
  assert.equal(expired.data.currentQuestion, null);
}
if (!process.argv.includes('--compose-deadline')) {
  const second = await create(other);
  await start(second.location, other, randomUUID());
}
const slots = await Promise.all([create(other), create(other)]);
const race = await Promise.all(slots.map((item) => start(item.location, other, randomUUID(), [200, 429])));
assert.deepEqual(race.map((result) => result.httpStatus).sort(), [200, 429]);
assert.equal(race.find((result) => result.httpStatus === 429).data.code, 'QUOTA_EXHAUSTED');
const blocked = await create(owner);
assert.equal((await start(blocked.location, owner, randomUUID(), 429)).data.code, 'QUOTA_EXHAUSTED');
assert.equal((await call('/api/v1/me/entitlements', 200, { token: owner })).data.features[0].used, 3);
assert.equal((await call('/api/v1/plans?audience=COMPANY', 200)).data.length, 2);
console.log('PASS: practice ownership, four languages, idempotency, resume, completion' +
  (process.argv.includes('--compose-deadline') ? ', committed expiry' : ''));
