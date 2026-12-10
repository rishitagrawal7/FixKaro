# FixKaro
Flutter apps in lib/; Fastify + Prisma + Postgres API in backend/.

## Efficiency
- Do simple tasks directly. These rules override plugin workflows: no
  brainstorming, plan or review ceremony for routine work.
- Standing permission to use the six project agents, only for real parallel or
  specialist gain. Prefer them over feature-dev agents. Use haiku for routine work.
- Pass file paths and findings when delegating; never re-explore or re-review.
- One writer per file. Stay in this checkout; ignore sibling worktrees.
- Report only: changed files, checks actually run, risks.
- Models: Haiku for simple tasks, Sonnet for routine coding; Opus only for complex
  architecture, database, payment or critical security. Keep thinking short.
- Read only relevant files and direct dependencies; reuse earlier findings. Never
  scan the whole repo for a small task or repeat an audit unless code changed.
- No agents by default; never two on the same analysis. Main session decides.
- Complex tasks: at most a 3-point plan, then execute.
- Minimal, targeted changes: keep the architecture; no unneeded dependencies,
  frameworks or docs.
- Run only relevant tests; full suites only for major changes or final release.
  Don't rerun passing tests unless affected code changed. Never claim unrun tests.
- Keep replies extremely concise; no repeated summaries.

## Safety
- Preserve uncommitted work; no unnecessary rewrites.
- Booking, payment or cash changes need relevant tests and one QA review.
- Confirm DATABASE_URL is local, without printing it, before DB-backed tests.
- Ask first: migrations, seeds/restores, production, deploys, destructive or
  permission changes. Never expose secrets.
