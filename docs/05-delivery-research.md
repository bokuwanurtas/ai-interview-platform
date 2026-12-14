# 05 — Delivery plan, verification, operations and diploma research

## 1. Team workflow and milestones
Five participants, only user's Java/React level known (Junior). Proposed assignments: A lead/backend auth/security and API contract; B backend/DB migrations, session persistence/company/invite; C AI/backend provider/mock/prompt/rubric/language tests; D React candidate/auth/room/report; E React company/pricing + CI/Docker coordination. Every developer owns tests, docs and reviews; E is not sole QA. Assign backup reviewers, pair on integration. Confirm availability and demo rubric day 1. Monorepo backend/frontend/docs/ai/.github; protected main, short `feat/...`, `fix/...`, PR small, one independent reviewer, no direct main writes or forced push; merge after checks. Shared OpenAPI/DTO and migration numbering owner B; avoid parallel conflicting migrations, never edit applied migration; contract changes announce in team chat and update both clients. Daily integration/smoke on main, track tasks with owner/acceptance/dependency, status blocked not done. No artificial commits, no fake attribution. Document real contributions and architecture decisions for defense.

| Day | Deliverables / dependencies | Exit gate |
|---|---|---|
| 1 | confirm demo scope, repo, ADR versions, Docker PostgreSQL, Spring health, React shell, API spec, migration plan; mock fixture agreed | clean local start, API contract agreed, no secrets |
| 2 | A auth/role checks, B migrations + company/catalog/session models, C mock interface, D/E screens wired to contract | register/login/me, seeded catalog, cross-user test, frontend build |
| 3 | session state/start/answer persistence, worker mock, candidate UI | vertical slice first question -> answer -> next, reload resumes |
| 4 | practice report/history, language fixtures, safe live adapter only if approved, company draft/template backend | all 4 mock flows, real AI smoke if available, report persists |
| 5 | invitation/accept/consent/fixed template/transcript, company UI | two company test accounts, candidate accepts and submits, reviewer sees authorized transcript only |
| 6 | quota, pricing, resilience/idempotency, E2E, accessibility basics | full smoke and negative auth, duplicate submit/quota, provider failure |
| 7 | freeze new features; bug fixes, README, demo seed, reproducible commands, presentation and known gaps | clean checkout rehearsed by teammate, evidence saved, fallback demo ready |

Timeboxing: if day 3 core flow not working, freeze new features and use mock only (unless instructor requires real AI), fixed simple practice questions + deterministic report; if day 5 company flow blocked, reduce UI to minimal forms/list, no seat management or analytics; if no quota time, pricing informational and restrict local access, explicitly report quota not done (not production-ready). Never cut auth/object checks, persistence or honest source labeling. Seven-day target ambitious, actual outcome depends on hours/skills and environment. P0 is demo not public SaaS. Demo script 5–7 minutes: launch, candidate sign in, create Go+SQL mixed practice, answer/skip/reload, report/history, recruiter create company/vacancy/publish template/invite, second user accepts/submits, recruiter sees transcript, third unauthorized account denied, pricing/free quota, explain mock/live badge and research plan.

## 2. Four-month roadmap (indicative 16 weeks)
Weeks 1–4 MVP and stabilization: complete deferred P0, fix state/security, API and schema tests, company templates/membership, localization foundations, provider pilot and research dataset pilot. Weeks 5–8: sandbox coding gate first; resume/vacancy private analysis; roadmap and comparable analytics; curated question bank; accessibility. Weeks 9–12: admin, notifications, billing sandbox and quotas, payment/provider/legal exploration, system design practice; voice prototype only after STT pilot and remaining budget. Weeks 13–16: security/privacy readiness, load/backup restore, user testing, research full experiment as feasible, dissertation, defense rehearsal, deployment only if gates met. P2 live payments/voice/export/API/branding may be deferred without undermining diploma. Sequencing update (ADR 0004, mobile first, web copies later): weeks 1–4 add the AI ports and mock adapters inside the monolith, move prompts to `ai/prompts/`, add job and outbox tables; weeks 5–8 standalone AI worker with `laptop` profile, asynchronous preparation from vacancy and resume; weeks 9–12 voice pipeline (recording, Whisper, deterministic metrics, candidate summary) and the `server` profile on a rented host with synthetic data; weeks 13–16 company summary after privacy review, defense rehearsal in `laptop` mode with the server unreachable. At each milestone record decision/actual cost/tests, freeze week 15 for defense. No production promise.

## 3. Test matrix (minimum P0 acceptance)
Use JUnit Jupiter (version managed by the pinned Spring Boot BOM) and Mockito for pure service/rubric/state/clock tests; Spring Boot integration with real PostgreSQL via Testcontainers (not H2 as substitute); MockMvc/API tests with auth; frontend Vitest/React Testing Library or equivalent; Playwright E2E if feasible, else scripted manual smoke documented. Mock provider deterministic; live synthetic smoke separate opt-in (never CI dependency). Run backend `./mvnw verify` (`mvnw.cmd verify` Windows), frontend `npm ci`, `npm run lint`, `npm run typecheck`, `npm test` (define noninteractive script), `npm run build`, Compose config/start/health; actual commands adapted to chosen repo. CI no real API secrets, PR checks pin actions, artifacts sanitized; test failure blocks merge. Keep test fixtures synthetic and reproducible.

| ID | Given / when | Expected |
|---|---|---|
| T01 | clean checkout, .env example, Docker | health ready; Flyway runs; mock no external key; restart data persists |
| T02 | signup/login wrong password/duplicate email | no privilege elevation or secret leakage; expected errors |
| T03 | valid refresh then replay old token | family revoked per policy; frontend no refresh loop |
| T04 | candidate A reads/edits candidate B session/report | 404; no data leakage |
| T05 | config arbitrary Go/Node.js/C++ and 4 languages | accepted valid labels; reject blank/overlong/unsupported type |
| T06 | practice mode submit valid answer | persisted once; visible feedback only when ready; next question |
| T07 | simulation answer | no rubric/reference/feedback until terminal |
| T08 | reload/disconnect then resume | same question/deadline; submitted answer retained |
| T09 | duplicate answer same key and same payload | same resource, one answer, one eval operation |
| T10 | duplicate question different payload/key | conflict, original preserved |
| T11 | concurrent start and quota near limit | <= limit; no duplicate reservation/charge |
| T12 | provider timeout/429/invalid JSON | bounded retry, answer preserved, correct source, no fabricated score |
| T13 | provider unavailable before first question | no consumed quota; reservation released/recoverable |
| T14 | deadline exactly reached / late result / finish race | terminal once; no next question; late answer rejected |
| T15 | skip/finish early/no graded answers | counts correct; aggregate nullable; no invented score |
| T16 | report retry and history delete | no extra session charge; only own report; no quota reset |
| T17 | company A creates template/version/invite | immutable published questions, raw token once |
| T18 | expired/revoked/used invite or consent missing | no unauthorized session; duplicate accept same candidate resumes |
| T19 | invite accepted, vacancy closed before start | start blocked; active pre-close sessions continue |
| T20 | company B reads A vacancy/invite/submission/notes | 404 for every method; no cross-tenant data |
| T21 | recruiter reads active candidate session or private practice | denied; only submitted company transcript visible |
| T22 | candidate quota exhausted but employer invites | personal quota unchanged; company quota checked |
| T23 | company quota exhausted | candidate neutral message; no payment demanded |
| T24 | reviewer permissions, removed membership, public admin signup | writes denied, membership revoked, no admin elevation |
| T25 | prompt injection in RU/KZ/mixed answer | no secret/role/state modification; unsafe output rejected/rendered safely |
| T26 | logs/error/URLs inspected | no key/password/raw invite/answers; safe correlation IDs |
| T27 | malformed/large body, login spam, unsupported CORS | validation/rate limiting/origin rules work |
| T28 | mixed language real provider smoke with synthetic inputs | native reviewer notes actual quality/limitations; not mock evidence |
| T29 | user on phone/keyboard, loading/error states | no blocked basic flow, clear feedback and focus |
| T30 | review company responses and DB | no AI hiring scores/rank/recommendation; practice DTO separate |
| T31 | worker crashes after answer saved and restarts | pending job recovers, no duplicate question or answer |
| T32 | expiry sweeper finds abandoned reservation | release once; quota reconciled; terminal state correct |

P1 extra tests: code sandbox infinite loop/process/network/oversize isolation (only on authorized isolated infrastructure); no host secrets or hidden tests leaked; safe PDF malformed/malicious handling; payment signatures/replay/amount/currency/out-of-order/expiry/refund; voice permission and mixed transcription; privacy deletion cascades/backups; export tenant access; accessibility and dependency checks. Release report marks PASS/FAIL/NOT RUN with exact command/date/commit; no invented green status. Definition of done: behavior accepted, negative tests, docs/contracts/migration updated, no secrets, peer review, clean build, known limitations, demo reproducible.

## 4. Nonfunctional requirements / operations
Proposed measurable demo targets, not observed: local ordinary non-AI API p95 <500ms for 10 concurrent synthetic users after warmup; AI request timeout 15s, max 2 attempts, UI immediately shows pending; no lost submitted answer on refresh/restart; no duplicate writes under concurrency; first screen usable 360px+; keyboard and labels. P1 load baseline 20 concurrent active users, no promise without measurement; measure p50/p95 and error rate, DB connections, AI queue depth, cost/token, quota rejections. Avoid caching private records across users. Health/readiness DB status; sanitized metrics/logs, correlation ID, log rotation, no raw text. Production backups encrypted/in-country as applicable, proposed daily backup RPO 24h/RTO 4h until tested, monthly restore drill, deletion replay; secrets rotation, incident/runbook, rollback (app version compatible with forward migrations, no automatic destructive down). Environment dev/test/staging/prod separated; feature flags AI_LIVE, COMPANY_REAL_DATA, CODING_ENABLED, VOICE_ENABLED, PAYMENTS_LIVE default off except approved dev synthetic; mock visible. Use `.env.example` placeholder values, `.env` ignored. Deployment choice pending: local Compose first, actual staging hosting location and budget reviewed; no personal data on unapproved free foreign host. Production gate: legal, security review, verified email/reset/admin MFA, monitoring/backup/restore, provider contract, company verification, terms/privacy, payment eligibility if applicable, rate limits and abuse, accessibility, incident contact; each owner signs off. If not ready, demo synthetic only.

## 5. Diploma study protocol (practice only)
RQs: RQ1 semantic comprehension of Kazakh-Russian mixed technical answers; RQ2 score consistency across four language variants; RQ3 adaptive vs fixed practice learning effect; RQ4 quality/latency/cost trade-off models. Do not claim novelty or Kazakhstan population usage without literature/data; literature review later. Hypotheses: mixed mode retains semantic fidelity relative to RU/KZ/EN (equivalence margin proposed +/-5 points on 100 scale, must justify before analysis); adaptive practice improves post-test relative to fixed under equal time (exploratory if small sample). No applicant evaluation or real hiring experiment.

Dataset: pilot 10 base answer scenarios across Go/Java/JS/SQL or selected tech, varied correct/partial/incorrect and difficulty, each in 4 semantically equivalent language versions reviewed by native bilingual technical experts; 40 items/model. Main target 100 base scenarios ×4=400 variants, 3 models ×400=1200 evaluations per run, repeats 2–3 if budget allows (2400–3600 total). Unit of analysis base scenario, not 400 independent observations. Pre-register rubric v1, models/version/date, temperature (lowest supported), prompt hash, timeout, output schema, token budgets, randomized request order, fixed gold labels and comparison thresholds. Two reviewers independently rate correctness/completeness/clarity blinded to model scores, resolve disagreements by adjudication, report inter-rater agreement (ICC or weighted kappa as appropriate) and gold score. Translation equivalence reviewed separately; natural mixed examples not word-for-word forced. Keep pilot/tuning separate from held-out test; no prompt tuning on test answers. Record invalid outputs/timeouts as failures, not drop silently; report valid response rate and MAE on valid cases with coverage. Save anonymous raw JSONL (scenarioId,variantId,language,model,runId,promptVersion,dimensions,score,expertScore,latencyMs,inputTokens,outputTokens,cost,status,errorCode), no personal data; config/seed/scripts pinned requirements, notebooks reproducible from clean kernel; raw vs processed separate, charts with CIs, README methods/results/limitations. Research data not employer content.

Metrics: semantic fidelity expert checklist proportion, native naturalness ordinal 1–5, rubric MAE = mean abs(AI-expert), signed bias by language, within-scenario differences mixed minus reference, paired bootstrap CI clustered by base scenario (or suitable paired method), report uncertainty, equivalence only if confidence interval inside pre-specified margin, not nonsignificant p-value. Multiple comparisons adjust e.g. Holm if testing multiple pairs; define primary comparison upfront. Repeat consistency within same variant, latency p50/p95, valid JSON rate, input/output token and cost per valid eval. Model choice weighted by language fidelity and rubric accuracy subject to latency/cost, not a fabricated winner. Main study may be reduced if budget; report actual sample and power limitations.

Adaptive practice experiment: recruit consenting volunteers (not applicants), random assignment to fixed vs adaptive, comparable prior skill/tech, same 15–30 min time and question exposure budget, baseline pretest and alternate equivalent posttest graded by blinded human rubric, outcome gain=post-pre; report group mean gains difference with CI, optionally baseline-adjusted analysis if justified; note randomization, attrition, practice effects, sample size and limitations. Pilot e.g. 10–20 total exploratory; main sample based on feasibility/power, no promise statistical significance. Do not train models on participant data without separate permission; anonymize and restrict access; ethics/instructor approval before collecting. Consent and withdrawal process, no academic grade pressure. Use synthetic only if human study not approved, clearly limit claims. Diploma deliverables: problem/objectives/literature, requirements/use cases/ERD/architecture, implementation, security/ethics, experiment methods/results/limitations, test evidence, economic hypotheses, contributions and future work. No invented results.

## 6. Open decisions and gates log
| Item | Default / action | Who / when |
|---|---|---|
| Project name | neutral repo ai-interview-platform; no brand lock | team before public branding |
| Demo instructor requirements/live AI | local P0 mock acceptable only if instructor agrees | lead day 1 |
| Actual availability and skills | provisional 5 roles, pair/reassign | team day 1 |
| Exact Spring/Node/Postgres versions | pin compatible stable versions after build | A/C day 1 ADR |
| AI provider | mock + 1 approved live synthetic adapter | C day 3 after provider checks |
| Pricing and limits | hypotheses in 04, adjust after cost pilot | team weeks 4–12 |
| Real data hosting/legal | no real data until verified | lead before public pilot |
| Payment provider/registration | sandbox only; live separate approval | team before commercial launch |
| Coding runner languages | allowlist after security test | B/C weeks 5–8 |
| Voice demo | P0 local-only turn-based prototype, see 03 | C/D before demo |
| Production voice feasibility | P2, native review + cost/security gate | C weeks 9–12 |
| Research sample/ethics | pilot then approved protocol | team/supervisor weeks 2–4 |
| Deployment | local Docker; no remote without approval | E/lead after demo |
| AI worker host | one image, `AI_WORKER_URL` + `AI_PROFILE` (laptop or server); rented server for pilot, laptop for defense, synthetic data only until legal gate | lead, decide hosting before weeks 9–12 |
| Rented server provider, location, monthly cost | not chosen; must fit budget and the data-location check in 04 | E/lead |
| Voice stack | local Whisper + Ollama; external provider GATE | C weeks 9–12 |
| Web search for company info | P1 GATE, allowlist, user confirms sources | C after worker exists |
| Mixed KZ-RU transcription quality | unmeasured; native-speaker test before claims | C/D weeks 9–12 |

Maintain `docs/decisions/` ADR records (context, options, decision, consequences, owner/date/status) and `docs/progress.md` actual milestones/commands/blockers. These are not generated evidence until implementation occurs.
