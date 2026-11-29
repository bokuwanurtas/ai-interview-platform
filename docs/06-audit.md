# 06 — Audit of original AGENTS.md and decision trace

Audit date: 2026-11-28. Reviewed original AGENTS.md (71 lines, 15,057 bytes) and conversation requirements. No application repository/source code was supplied or audited. This is a requirements/architecture review, not a code security audit. The revised files propose a baseline; tests and implementation remain to be performed. Detailed future features are design guidance, not a promise that no refactoring will ever be needed. Keep future exact schemas and APIs incremental until validated.

| Risk / original omission | Severity | Revised resolution / authoritative doc |
|---|---|---|
| Overambitious 7-day MVP with junior team | Critical | P0/floor/cuts/daily exit gates, mock and fixed questions fallback (01,05) |
| User exclusively candidate/recruiter, tenant ownership vague | Critical | single user with memberships, per-company roles, scoped repositories, separate DTOs, negative tests (01,02,04,05) |
| Corporate and practice score confusion in earlier discussion | Critical | no AI employment evaluation/rank/recommendation; company fixed questions and human review, private practice only (AGENTS,01,03,04) |
| Missing interview transition rules, timer, reconnect | Critical | state machine, server clock, terminal rules, resume, skip/cancel/finish, pending report (02) |
| Double submit/charge, crash during AI call | Critical | unique constraints/idempotency, transaction and operation lease, quota ledger, recovery (02,04,05) |
| Invitations raw tokens/expiry and template versioning vague | Critical | hashed single-use token, bound candidate, immutable published templates, close/revoke rules (01,02,04) |
| DB just names, no data invariants | High | P0 dictionary, FK/unique/check/index and ERD, future entities scoped (02) |
| API routes/error contracts missing | High | versioned REST table, payload samples, paging/status/error and auth semantics (02) |
| AI task/provider interface too generic | High | bounded context, schema, failure handling, budget, no authority, explicit sources (03) |
| Adaptation and scoring unspecified | High | rubric weights, thresholds, coverage, question budget, example JSON and deterministic aggregate (03) |
| Code-switching described only by prompt | High | separate UI/interview/report language, test cases, native verification, no linguistic penalty (03) |
| Mock could be mistaken for live / arbitrary topics guaranteed | High | explicit source and unsupported/failure path, separate executable allowlist (03) |
| Security and data retention high-level | Critical | auth/token/CSRF/roles, consent, retention proposals, legal/provider gates, logging (04) |
| Pricing inconsistent with usage | High | plan limits, accounting windows, reservation rules, retries, unit economics and payment sandbox (04) |
| Sandbox/voice/resume risks underdescribed | Critical | execution isolation, microphone consent/transcript fallback, restricted PDF extraction (03) |
| Team roles without contract ownership and integration | High | daily merge/test, PRs, migration owner, scope freeze and demo script (05) |
| No concrete release checks | High | 32 acceptance scenarios plus later tests, NFRs, operational gates (05) |
| Research sample treated as independent / no uncertainty | High | paired scenario unit, reviewer gold, bootstrap CI, equivalence, pilot/test separation, ethics (05) |
| One huge AGENTS file risks unnecessary context | Medium | compact AGENTS plus domain documents explicitly read, version/ADR rules (AGENTS) |

## External checks performed (2026-11-28)
- Spring AI reference getting started: https://docs.spring.io/spring-ai/reference/getting-started.html ; Spring AI release announcement https://spring.io/blog/2026/11/20/spring-ai-2-1-0-GA-available-now/ . Versions must be chosen as compatible pairs, with actual build and stable BOM; no exact dependency pins verified in a repo.
- Gemini Developer API pricing https://ai.google.dev/gemini-api/docs/pricing — free-tier handling may permit product improvement; model/tier availability and data terms vary. Free quota, Kazakhstan eligibility, API key and actual costs not verified by live requests. No real applicant data in development.
- Kazakhstan law official entry https://adilet.zan.kz/rus/docs/Z1300000094 (JS-only page in browsing environment), accessible English legal text https://old.adilet.zan.kz/eng/docs/Z1300000094 and government copy https://www.gov.kz/org/aqmola/documents/details/176880?lang=en . Storage in Kazakhstan and cross-border transfer restrictions are material; current amendments and full applicability need local professional review, not assumed resolved by this audit.
- OWASP API BOLA https://api-security.owasp.org/editions/2023/en/0xa1-broken-object-level-authorization/ and prompt injection https://cheatsheetseries.owasp.org/cheatsheets/LLM_Prompt_Injection_Prevention_Cheat_Sheet.html — verify object-level access and enforce trust boundaries outside LLM prompts.
- Codex workflow guidance https://developers.openai.com/cookbook/examples/codex/iterating-development-workflows-with-codex — use concise repository-wide guidance with separate context and milestone verification; no claim all docs automatically injected.

## Decisions made without explicit user approval
Preserved: five people, Junior user, seven days/four months, 10k KZT, Java/Spring/React/Postgres, any IT topic, mixed KZ/RU plus pure KZ/RU/EN, hybrid and monetization. Proposed rather than approved: single-account memberships, no P0 pause, fixed company template, precise quota/price assumptions, JWT refresh strategy, rubric and adaptation thresholds, retention periods, UI RU default, daily schedule, P2 stretch for voice/live payment, research sample and equivalence margin. Treat as reversible baseline except hard security/privacy boundaries. Product name, exact demo expectations, team hours/skills, provider/versions, legal and payment setup unresolved. Do not let Codex interpret future features as day-1 tasks. Detailed P1/P2 API and physical migrations deliberately deferred to phase opening; do not over-engineer speculative features.
