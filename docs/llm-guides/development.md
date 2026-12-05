# Development and verification

## Agent workflow

Follow this workflow for repository tasks. It supplements, and never overrides,
[`AGENTS.md`](../../AGENTS.md) or the applicable task guide.

1. **Scope the task.** Identify the requested outcome and acceptance criteria.
   Ask for clarification when ambiguity could change the behavior or scope.
2. **Explore before editing.** Read `AGENTS.md`, the architecture guide and the
   relevant task guide. Trace existing code, tests and conventions; check the
   working tree so existing changes are preserved. Research external approaches
   when the task depends on current APIs, libraries or practices.
3. **Plan proportionally.** Small, clear fixes need no formal plan. For
   non-trivial, multi-file or higher-risk work, share a concise plan and key
   assumptions before implementation; resolve decisions that would materially
   change the result.
4. **Implement the smallest correct change.** Follow established project
   patterns, keep the diff focused, and add or update tests and documentation
   where appropriate. Preserve all repository constraints.
5. **Verify with feedback loops.** Run focused checks while iterating, then the
   applicable checks required by this guide and the task-specific guidance.
   Report failures honestly; do not claim checks passed if they were not run.
6. **Review and report.** Inspect the final diff, summarize the behavior changed,
   and list the checks run and any remaining caveats.

### Optional skills

Skills provide task-specific instructions; they supplement but do not override
repository guidance or replace tests and verification. Use them only when the
task matches and they are available in the active environment. These references
do not mean skill files are vendored here: do not fetch, install, copy or commit
them as part of a task unless explicitly requested.

| Task | Optional skill |
| --- | --- |
| UI/UX design work | [UI UX Pro Max](https://github.com/nextlevelbuilder/ui-ux-pro-max-skill) |
| A requested code review or separate review pass | [Code Review](https://github.com/awesome-skills/code-review-skill) |
| Architecture, workflow or code-backed diagrams | Locally available `archify` skill |

When using a skill, continue to follow the applicable repository guides—for
example, UI work must still follow the [design system guide](design-system.md).

## Environment and commands

Use the Ruby version in [`.ruby-version`](../../.ruby-version) and dependencies in
[`Gemfile`](../../Gemfile) / [`package.json`](../../package.json).
[CONTRIBUTING.md](../../CONTRIBUTING.md) describes local and devcontainer setup.
Start environment configuration from [`.env.local.example`](../../.env.local.example)
and [`.env.test.example`](../../.env.test.example); never commit secrets or local credentials.

These are command references, not permission to start servers, restart the app,
edit credentials or automatically migrate a database. Run setup/database operations
only when that environment work has been explicitly requested. In particular,
`bin/setup` prepares the database and restarts the app; it is not a read-only check.

| Task | Command |
| --- | --- |
| Initial setup | `cp .env.local.example .env.local` (only if the file does not exist), then `bin/setup` |
| Development processes | `bin/dev` (Rails, Sidekiq, Tailwind watcher) |
| Rails console | `bin/rails console` |
| Database preparation / migration | `bin/rails db:prepare` / `bin/rails db:migrate` |
| Database rollback / seed | `bin/rails db:rollback` / `bin/rails db:seed` |
| Full behavioral suite | `bin/rails test` |
| One file / test at a line | `bin/rails test test/models/account_test.rb` / `bin/rails test test/models/account_test.rb:42` |
| Reset test database and test | `bin/rails test:db` (database-changing task) |
| System tests | `DISABLE_PARALLELIZATION=true bin/rails test:system` |
| Ruby lint | `bin/rubocop` |
| Safe Ruby autocorrection | `bin/rubocop -a` (`-A` also enables unsafe corrections) |
| JavaScript/TypeScript lint / fix | `npm run lint` / `npm run lint:fix` |
| Biome formatting check / fix | `npm run format:check` / `npm run format` |
| Security analysis | `bin/brakeman --no-pager` |
| Ruby dependency audit | `bundle exec bundler-audit check --update` |

Lookbook is mounted at `/design-system` outside production; see
[`config/routes.rb`](../../config/routes.rb). Letter Opener supports development
email previews. Use Docker/devcontainers where useful for consistent environments.

## Before opening a pull request

Run these checks locally before **every** PR. All required checks must pass before
PR creation; the full suite is also required to be green before pushing.

1. `bin/rails test` — the full Minitest suite is always required.
2. `DISABLE_PARALLELIZATION=true bin/rails test:system` — required when system tests
   are applicable to the change; keep system-test additions focused on critical flows.
3. `bin/rubocop -f github -a` — Ruby lint with safe autocorrection.
4. `bundle exec erb_lint ./app/**/*.erb -a` — ERB lint with autocorrection.
5. `npm run lint` — keep Biome clean. Use `npm run format:check` for formatting
   changes and `npm run format` when corrections are needed.
6. `bin/brakeman --no-pager` — security analysis for every PR.

Inspect autocorrections before committing; keep the diff focused. Record checks
and any failures accurately. Focused tests help during development but do not
replace the required full pre-PR suite.

The Ruby CI security job also runs `bundle exec bundler-audit check --update`.
Unlike Brakeman (application-code analysis), this checks locked gem versions
against ruby-advisory-db, refreshing the database on each run. Advisory matches
and database-update failures fail the job. Fix affected dependencies rather than
adding blanket ignores; a version match still needs application-specific triage.

CI has its own executable definition in [`.github/workflows/ci.yml`](../../.github/workflows/ci.yml)
and callers. Its unit and system jobs are separate; CI runs system tests even though
the local checklist makes them conditional on applicability. Local ERB lint is an
existing additional requirement. Passing local checks does not replace the
[contributor requirement](../../CONTRIBUTING.md#making-a-pull-request) for green
GitHub checks and an up-to-date branch before requesting review.

## System tests in a devcontainer

The [devcontainer configuration](../../.devcontainer/docker-compose.yml) includes
Selenium Chromium and sets `SELENIUM_REMOTE_URL`; no local Chrome is needed there.
Run `DISABLE_PARALLELIZATION=true bin/rails test:system`. The browser runs
headless, as in CI. To watch it, add `E2E_BROWSER=chrome` and open
`http://localhost:7900` or `http://localhost:4444` (development password: `secret`).
Keep such a run serial: headed sessions share the node's display, and one session's
window interrupts hovers in another.
