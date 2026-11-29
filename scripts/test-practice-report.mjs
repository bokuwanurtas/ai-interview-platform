import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { spawnSync } from 'node:child_process';

const base = new URL(process.argv[2] ?? 'http://127.0.0.1:58084');
assert.ok(['localhost', '127.0.0.1'].includes(base.hostname), 'Use disposable local test data.');

async function call(path, status, { token, method = 'GET', body, key } = {}) {
  const headers = { Origin: 'http://127.0.0.1:5173' };
  if (token) headers.Authorization = 'Bearer ' + token;
  if (key) headers['Idempotency-Key'] = key;
  if (body) headers['Content-Type'] = 'application/json';
  const result = await fetch(new URL('/api/v1' + path, base), {
    method, headers, body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(10000),
  });
  const data = result.status === 204 ? undefined : await result.json();
  assert.equal(result.status, status, method + ' ' + path + ' ' + (data?.code ?? ''));
  return data;
}

async function account() {
  const body = { email: 'report-' + randomUUID() + '@example.test', password: 'synthetic report password' };
  await call('/auth/register', 201, { method: 'POST', body });
  return (await call('/auth/login', 200, { method: 'POST', body })).accessToken;
}

const owner = await account();
const other = await account();
const draft = () => call('/practice/interviews', 201, { token: owner, method: 'POST', body: {
  specialization: 'BACKEND', technologies: [{ label: 'Go' }], type: 'TECHNICAL',
  level: 'JUNIOR', language: 'RUSSIAN', reportLanguage: 'ENGLISH', mode: 'SIMULATION',
  questionCount: 4, durationSeconds: 600,
} });
const session = await draft();
const path = '/interviews/' + session.id;
await call(path + '/report', 401);
await call(path + '/report', 404, { token: other });
assert.equal((await call(path + '/report', 200, { token: owner })).status, 'PENDING');
const active = await call(path + '/start', 200, { token: owner, method: 'POST', key: randomUUID() });
const skip = { token: owner, method: 'POST', key: randomUUID(), body: { questionId: active.currentQuestion.id } };
await call(path + '/skip', 202, skip);
await call(path + '/skip', 202, skip);
const next = await call(path, 200, { token: owner });
assert.equal(next.currentQuestion.ordinal, 2);
const text = '  Synthetic private answer.\nPreserve whitespace.  ';
await call(path + '/answers', 202, { token: owner, method: 'POST', key: randomUUID(),
  body: { questionId: next.currentQuestion.id, text } });
await call(path + '/finish', 400, { token: owner, method: 'POST', key: randomUUID(), body: { confirm: false } });
const finish = { token: owner, method: 'POST', key: randomUUID(), body: { confirm: true } };
assert.equal((await call(path + '/finish', 200, finish)).status, 'COMPLETED');
await call(path + '/finish', 200, finish);
assert.equal((await call(path, 200, { token: owner })).reportStatus, 'PENDING');
const report = await call(path + '/report', 200, { token: owner });
assert.equal(report.finishReason, 'EARLY_FINISH');
assert.equal(report.reportLanguage, 'ENGLISH');
assert.equal(report.status, 'PARTIAL');
assert.equal(report.aggregateScore, null);
assert.equal(report.gradedCount, 0);
assert.equal(report.answeredCount, 1);
assert.equal(report.skippedCount, 1);
assert.equal(report.notReachedCount, 2);
assert.equal(report.feedback[0].answer, text);
assert.deepEqual(await call(path + '/report', 200, { token: owner }), report);
assert.equal((await call(path, 200, { token: owner })).reportStatus, 'PARTIAL');
const cancelled = await draft();
const cancel = { token: owner, method: 'POST', key: randomUUID() };
await call('/interviews/' + cancelled.id + '/cancel', 200, cancel);
await call('/interviews/' + cancelled.id + '/cancel', 200, cancel);
assert.equal((await call('/interviews/' + cancelled.id + '/report', 200, { token: owner })).finishReason, 'CANCELLED');
const history = await call('/me/interviews?tech=GO&size=1', 200, { token: owner });
assert.equal(history.total, 2);
assert.equal(history.items.length, 1);
assert.equal((await call('/me/interviews?status=COMPLETED', 200, { token: owner })).items[0].id, session.id);
assert.equal((await call('/me/interviews', 200, { token: other })).total, 0);
console.log('PASS: private history, skip, finish, cancel, report snapshot and unavailable score');


const deletePath = '/practice/interviews/' + session.id;
await call(deletePath, 401, { method: 'DELETE' });
await call(deletePath, 404, { method: 'DELETE', token: other });
const stillDraft = await draft();
await call('/practice/interviews/' + stillDraft.id, 409, { method: 'DELETE', token: owner });
await call(deletePath, 204, { method: 'DELETE', token: owner });
await call(path, 404, { token: owner });
await call(path + '/report', 404, { token: owner });
await call(path + '/start', 404, { token: owner, method: 'POST', key: randomUUID() });
assert.equal((await call('/me/interviews?status=COMPLETED', 200, { token: owner })).total, 0);
assert.equal((await call('/me/entitlements', 200, { token: owner })).features[0].used, 1);

if (process.argv.includes('--compose-purge')) {
  assert.equal(base.origin, 'http://127.0.0.1:58084');
  assert.match(session.id, /^[0-9a-f-]{36}$/);
  const sql = (query) => {
    const result = spawnSync('docker', ['compose','--env-file','.env.example','-p','ai-interview-day4-test',
      'exec','-T','postgres','psql','-U','interview','-d','interview','-At','-v','ON_ERROR_STOP=1','-c',query],
      { encoding: 'utf8' });
    assert.equal(result.status, 0, 'Isolated PostgreSQL query failed');
    return result.stdout.trim();
  };
  const id = session.id;
  assert.equal(sql("SELECT count(*) FROM practice_reports WHERE interview_id='" + id + "'"), '1');
  sql("UPDATE interviews SET deleted_at=now()-interval '25 hours' WHERE id='" + id + "'");
  let purged = false;
  for (let attempt = 0; attempt < 15; attempt++) {
    await new Promise((resolve) => setTimeout(resolve, 500));
    if (sql("SELECT count(*) FROM interviews WHERE id='" + id + "'") === '0') {
      purged = true;
      break;
    }
  }
  assert.ok(purged, 'Scheduler must purge the aged synthetic interview');
  assert.equal(sql("SELECT count(*) FROM practice_quota_events WHERE session_key='" + id + "' AND interview_id IS NULL"), '1');
  assert.equal(sql("SELECT count(*) FROM practice_reports WHERE interview_id='" + id + "'"), '0');
  assert.equal(sql("SELECT count(*) FROM answers WHERE interview_id='" + id + "'"), '0');
  assert.equal((await call('/me/entitlements', 200, { token: owner })).features[0].used, 1);
}
console.log('PASS: private deletion, ownership, quota preservation' + (process.argv.includes('--compose-purge') ? ', scheduler purge' : ''));