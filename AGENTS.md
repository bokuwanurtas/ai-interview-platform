# Hybrid AI Interview Platform — repository instructions v2.0

## Read first
This project is a Kazakhstan-focused B2C+B2B multilingual IT interview practice and recruitment workflow platform. Five students, user's Java/React level Junior, MVP in 7 days, diploma defense in 4 months, initial total budget 10,000 KZT. Product name not approved. Implementation: Java 21/Spring Boot, React/TypeScript, PostgreSQL; interview subject matter is NOT limited to Java. Four interview languages: English, Russian, Kazakh, Kazakh-Russian Mixed (natural code-switching, English technical terms allowed). Explanations and team-facing summaries in Russian; code, identifiers, API schemas in English.

Read the following files explicitly before implementation; do not assume they are automatically injected. Each owns its respective domain:
- `docs/01-product.md` — product requirements, roles, UI, user journeys, phased scope.
- `docs/02-architecture-data-api.md` — architecture, entities, API contract, state machines and consistency.
- `docs/03-ai-language.md` — AI behavior, practice rubric, mixed language, coding/voice/resume extensions.
- `docs/04-security-billing.md` — permissions, privacy, billing, quotas, payment and deployment gates.
- `docs/05-delivery-research.md` — schedule, team, acceptance tests, operations, experiments and open decisions.
- `docs/06-audit.md` — audit and source verification; not an independent requirements source.

User-approved constraints above are fixed. Detailed defaults in docs are proposed v2 baseline, not all user-approved. If inconsistent, stop only on material conflict, report it, propose smallest reversible change; update the owning document and affected contracts together. Phase labels P0 (required 7-day demo), P1 (4-month target), P2 (stretch), GATE (requires approval/verification before real deployment) govern scope. Never implement later phases simply because they are specified. No claim that specs or code are already tested. See `START_CODEX.md` for first task.

## Non-negotiable boundaries
- Private practice scores, history and resume NEVER shared with employer. Company sees only submitted interview content explicitly associated with its own invitation, within agreed consent. Candidate sees own submitted transcript. No AI employment scores, ranking, suitability prediction, automatic selection/rejection or hiring recommendations. Recruiter workflow is evidence collection and human review; training score not reused. No inference of personality, accent quality, protected traits or emotion for hiring.
- No real applicant data to unapproved providers; synthetic data only for demo. Review Kazakhstan privacy law, localization and transfer, provider terms and business/payment conditions before real usage. No secrets, raw card data, public CV links or raw PII in logs. No paid services, pushes, deployment, external emails or production writes without explicit authorization.
- Never execute candidate code in main backend; separate sandbox or omit execution. Never silently use mock AI as live AI. AI output untrusted; backend owns access, state, time, quotas and score calculation. No model tools with access to secrets or application write operations.
- Secure endpoints with authentication, role and object/tenant ownership; no user-supplied role elevation. Never disable security or tests to make demo pass.

## Engineering workflow
Modular monolith, Maven wrapper, version-pinned Spring dependencies and JS lockfile, PostgreSQL/Flyway, Spring Security, JPA, DTO validation, React/Vite/TypeScript. Prefer a single provider adapter plus deterministic mock, one backend instance for demo. Use official compatibility docs and choose supported stable versions in ADR; no speculative microservices, Redis or Kubernetes. Feature packages; explicit contracts; keep controllers thin, transactions at service layer; no JPA entities in API. Do not add empty feature packages. Use UTC for persisted instants, KZT integer minor units for money. Use migrations, not schema auto-update. No raw HTML rendering from AI/user data.

Inspect existing repo, Git state and environment first. Preserve work; do not overwrite unrelated files. Before implementing a milestone, list files, risks, acceptance tests and decisions. Work in small vertical slices; stop at selected milestone, not whole roadmap. Keep docs and API contract synchronized; version breaking changes. Never fabricate successful tests. Run relevant Maven, frontend and integration checks; report exact commands, results, failures and blockers. Update README Windows/Docker setup, .env.example, demo flow, actual known limitations, and implementation progress. Commit/push only with authorization; no destructive migrations or secret exposure. Ask only essential questions; use documented reversible defaults otherwise. For each PR, check tenant isolation, retries/idempotency, compatibility, missing tests and scope creep. Favor simple code understood by junior developers.
