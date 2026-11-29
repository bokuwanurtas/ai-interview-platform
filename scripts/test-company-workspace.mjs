import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { spawnSync } from 'node:child_process';

const base = new URL(process.argv[2] ?? 'http://127.0.0.1:58084');
assert.ok(['localhost', '127.0.0.1'].includes(base.hostname), 'Use disposable local test data.');
async function call(path, status, token, method = 'GET', body, key) {
  const headers = { Origin: 'http://127.0.0.1:5173' };
  if (token) headers.Authorization = 'Bearer ' + token;
  if (key) headers['Idempotency-Key'] = key;
  if (body) headers['Content-Type'] = 'application/json';
  const response = await fetch(new URL('/api/v1' + path, base), {
    method, headers, body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(10000),
  });
  const data = await response.json();
  assert.ok((Array.isArray(status) ? status : [status]).includes(response.status), method + ' ' + path + ' ' + (data.code ?? ''));
  return data;
}

async function account() {
  const body = { email: 'company-' + randomUUID() + '@example.test', password: 'synthetic company password' };
  await call('/auth/register', 201, null, 'POST', body);
  return (await call('/auth/login', 200, null, 'POST', body)).accessToken;
}

const owner = await account();
const stranger = await account();
await call('/companies', 401);
await call('/companies', 400, owner, 'POST', { name: 'Invalid URL', website: 'javascript:alert(1)' });
const company = await call('/companies', 201, owner, 'POST', { name: 'Synthetic company' });
assert.equal(company.role, 'OWNER');
assert.equal((await call('/me', 200, owner)).companyMemberships[0].companyId, company.id);
const companyPath = '/companies/' + company.id;
assert.deepEqual(await call('/companies', 200, stranger), []);
await call(companyPath, 404, stranger);
await call(companyPath + '/vacancies', 404, stranger);
const vacancyInput = { title: 'Synthetic vacancy', description: 'Synthetic description',
  level: 'JUNIOR', technologies: [{ label: 'Go' }] };
await call(companyPath + '/vacancies', 404, stranger, 'POST', vacancyInput);
const vacancy = await call(companyPath + '/vacancies', 201, owner, 'POST', vacancyInput);
assert.equal(vacancy.status, 'DRAFT');
const vacancyPath = companyPath + '/vacancies/' + vacancy.id;
assert.equal((await call(vacancyPath, 200, owner, 'PATCH', { version: 0, status: 'OPEN' })).status, 'OPEN');
await call(vacancyPath, 409, owner, 'PATCH', { version: 0, status: 'CLOSED' });
const input = { language: 'KAZAKH_RUSSIAN_MIXED', durationSeconds: 900, policyVersion: 'demo-v1', questions: [
  { text: 'Synthetic question A?', topic: 'Testing', reviewerReference: 'Private synthetic reference.' },
  { text: 'Synthetic question B?', topic: 'Debugging' },
] };
await call(vacancyPath + '/templates', 404, stranger, 'POST', input);
const draft = await call(vacancyPath + '/templates', 201, owner, 'POST', input);
assert.equal(draft.status, 'DRAFT');
const publishPath = companyPath + '/templates/' + draft.id + '/publish';
await call(publishPath, 404, stranger, 'POST', { version: 0 });
const published = await call(publishPath, 200, owner, 'POST', { version: 0 });
assert.equal(published.status, 'PUBLISHED');
assert.deepEqual(published.questions.map((item) => item.text), input.questions.map((item) => item.text));
await call(publishPath, 409, owner, 'POST', { version: 1 });
await call(vacancyPath + '/templates', 404, stranger);
assert.deepEqual((await call(vacancyPath + '/templates', 200, owner))[0], published);
assert.equal((await call(companyPath + '/vacancies', 200, owner)).items[0].status, 'OPEN');
const candidate = await account();
const otherCompany = await call('/companies', 201, stranger, 'POST', { name: 'Synthetic other tenant' });
const invitePath = companyPath + '/invitations';
const invite = await call(invitePath, 201, owner, 'POST', { vacancyId: vacancy.id, templateId: published.id });
assert.match(invite.token, /^[A-Za-z0-9_-]{43}$/);
const listed = await call(invitePath, 200, owner);
assert.equal(listed.items[0].id, invite.id);
assert.equal('token' in listed.items[0], false);
const preview = await call('/invitations/preview', 200, null, 'POST', { token: invite.token });
assert.equal(preview.policyVersion, 'demo-v1');
assert.equal('questions' in preview, false);
const consent = { token: invite.token, policyVersion: preview.policyVersion, consent: true };
await call('/invitations/accept', 401, null, 'POST', consent, randomUUID());
await call('/invitations/accept', 403, candidate, 'POST', { ...consent, consent: false }, randomUUID());
const key = randomUUID();
const accepted = await Promise.all([
  call('/invitations/accept', [200, 201], candidate, 'POST', consent, key),
  call('/invitations/accept', [200, 201], candidate, 'POST', consent, key),
]);
assert.equal(accepted[0].sessionId, accepted[1].sessionId);
await call('/invitations/accept', 404, stranger, 'POST', consent, randomUUID());
const interview = '/interviews/' + accepted[0].sessionId;
const submission = companyPath + '/submissions/' + accepted[0].sessionId;
await call(interview, 404, owner);
await call(submission, 404, owner);
await call(interview + '/transcript', 404, candidate);
await call(vacancyPath, 200, owner, 'PATCH', { version: 1, status: 'CLOSED' });
await call(interview + '/start', 409, candidate, 'POST', undefined, randomUUID());
await call(vacancyPath, 200, owner, 'PATCH', { version: 2, status: 'OPEN' });
const startKey = randomUUID();
const first = await call(interview + '/start', 200, candidate, 'POST', undefined, startKey);
assert.deepEqual(await call(interview + '/start', 200, candidate, 'POST', undefined, startKey).then(x => x.currentQuestion), first.currentQuestion);
assert.equal(first.kind, 'COMPANY');
assert.equal(first.currentQuestion.source, 'COMPANY_FIXED');
assert.equal(first.currentQuestion.text, 'Synthetic question A?');
assert.equal(JSON.stringify(first).includes('Private synthetic reference'), false);
await call(invitePath + '/' + invite.id + '/revoke', 409, owner, 'POST');
await call(submission, 404, owner);
await call(interview + '/cancel', 409, candidate, 'POST', undefined, randomUUID());
const answer = { questionId: first.currentQuestion.id, text: 'Synthetic candidate reply.' };
const answerKey = randomUUID();
await call(interview + '/answers', 202, candidate, 'POST', answer, answerKey);
await call(interview + '/answers', 202, candidate, 'POST', answer, answerKey);
const second = await call(interview, 200, candidate);
assert.equal(second.currentQuestion.text, 'Synthetic question B?');
await call(interview + '/skip', 202, candidate, 'POST', { questionId: second.currentQuestion.id }, randomUUID());
assert.equal((await call('/me/entitlements', 200, candidate)).features[0].used, 0);
assert.equal((await call(companyPath + '/submissions', 200, owner)).total, 1);
await call('/companies/' + otherCompany.id + '/submissions/' + accepted[0].sessionId, 404, stranger);
const own = await call(interview + '/transcript', 200, candidate);
assert.equal(own.transcript.length, 2);
const invitedHistory = await call('/me/interviews?kind=COMPANY&tech=Go', 200, candidate);
assert.equal(invitedHistory.items[0].id, accepted[0].sessionId);
assert.equal((await call('/me/interviews?kind=COMPANY', 200, owner)).total, 0);
assert.equal(own.transcript[0].answer, answer.text);
assert.equal(own.transcript[1].status, 'SKIPPED');
await call(interview + '/report', 404, candidate);
await call('/practice/interviews/' + accepted[0].sessionId, 404, candidate, 'DELETE');
await call(interview + '/transcript', 404, owner);
await call(submission + '/notes', 201, owner, 'POST', { note: 'Synthetic recruiter note.' });
assert.ok((await call(submission + '/review', 200, owner, 'POST')).reviewedAt);
const reviewed = await call(submission, 200, owner);
assert.deepEqual(reviewed.transcript, own.transcript);
assert.equal(reviewed.notes[0].note, 'Synthetic recruiter note.');
assert.equal('notes' in (await call(interview + '/transcript', 200, candidate)), false);
assert.equal('score' in reviewed, false);
const revoked = await call(invitePath, 201, owner, 'POST', { vacancyId: vacancy.id, templateId: published.id });
await call(invitePath + '/' + revoked.id + '/revoke', 200, owner, 'POST');
await call('/invitations/preview', 404, null, 'POST', { token: revoked.token });
if (process.argv.includes('--compose-quota')) {
  assert.equal(base.origin, 'http://127.0.0.1:58085');
  const sessionId = accepted[0].sessionId;
  assert.match(sessionId, /^[0-9a-f-]{36}$/);
  const sql = `
    WITH fixture AS (
      SELECT s.*, i.created_by FROM company_interview_sessions s
      JOIN company_invitations i ON i.id=s.invitation_id WHERE s.id='${sessionId}'
    ), invitations AS (
      INSERT INTO company_invitations(id,company_id,vacancy_id,template_id,token_hash,expires_at,created_by)
      SELECT gen_random_uuid(),f.company_id,f.vacancy_id,f.template_id,
             encode(sha256(gen_random_uuid()::text::bytea),'hex'),now()+interval '1 day',f.created_by
      FROM fixture f CROSS JOIN generate_series(1,28)
      RETURNING id,company_id,vacancy_id,template_id
    )
    INSERT INTO company_interview_sessions(id,invitation_id,company_id,vacancy_id,template_id,candidate_id,
        consent_policy_version,consented_at,status,current_ordinal,started_at,deadline_at,finished_at)
    SELECT gen_random_uuid(),i.id,i.company_id,i.vacancy_id,i.template_id,f.candidate_id,
           f.consent_policy_version,now(),'COMPLETED',1,now(),now()+interval '15 minutes',now()
    FROM invitations i CROSS JOIN fixture f;
    SELECT count(*) >= 4 FROM audit_events WHERE company_id=(SELECT company_id FROM company_interview_sessions WHERE id='${sessionId}');
  `;
  const fixture = spawnSync('docker', ['compose', '--env-file', '.env.example', '-p', 'ai-interview-day5-test',
    'exec', '-T', 'postgres', 'psql', '-U', 'interview', '-d', 'interview', '-At', '-v', 'ON_ERROR_STOP=1', '-c', sql],
  { encoding: 'utf8' });
  assert.equal(fixture.status, 0, 'Disposable quota fixture and audit check must succeed');
  assert.match(fixture.stdout, /INSERT 0 28/);
  assert.match(fixture.stdout, /\bt\b/);
  const next = [];
  for (let i = 0; i < 2; i++) {
    const item = await call(invitePath, 201, owner, 'POST', { vacancyId: vacancy.id, templateId: published.id });
    next.push(await call('/invitations/accept', 201, candidate, 'POST', { ...consent, token: item.token }, randomUUID()));
  }
  const starts = await Promise.all(next.map((item) =>
    call('/interviews/' + item.sessionId + '/start', [200, 429], candidate, 'POST', undefined, randomUUID())));
  assert.equal(starts.filter((item) => item.status === 'IN_PROGRESS').length, 1);
  assert.equal(starts.filter((item) => item.code === 'QUOTA_EXHAUSTED').length, 1);
  assert.equal((await call('/me/entitlements', 200, candidate)).features[0].used, 0);
}
console.log('PASS: tenant isolation, fixed template, single-use consent, private quota separation, transcript and recruiter notes');
