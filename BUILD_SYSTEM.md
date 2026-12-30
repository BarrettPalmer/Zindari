# Build system

Today it consists of shell scripts around SwiftPM.

| Script | Purpose |
|---|---|
| `Scripts/build-web.sh <package> <executable> [embedded or full]` | Release build into `<package>/dist/` |
| `node Scripts/create.mjs <folder> [--server]` | Creates a new application outside this repository, with a README, a test and, if wanted, a server |
| `node Scripts/dev.mjs <package> <browser executable> [server executable]` | Builds, shows and rebuilds an application while you edit it |
| `Scripts/check.sh` | Static checks, public API, native tests |
| `Scripts/check.sh --static` | Static checks only; takes seconds |
| `Scripts/check.sh --web` | Everything, then web builds, reproducibility and browser tests |
| `Scripts/with-database.sh <command>` | Runs a command with a temporary PostgreSQL server |
| `Scripts/check-container.sh [browser]` | Builds the example's container and tests it with a database and browsers |
| `Scripts/check-isolation.sh` | No research material, submodules, links or undeclared dependencies |
| `Scripts/check-standards.mjs` | [Coding standards](CODING_STANDARDS.md), including module boundaries |
| `Scripts/test-checks.mjs` | Proves that the standards check rejects each violation |
| `Scripts/copy-local-documents.sh` | Copies documents that Git does not contain into a new worktree |
| `Scripts/agent-hook.mjs` | Called by the Claude Code and Codex hooks; runs the static checks |
| `Scripts/test-agent-hooks.mjs` | Runs both configured hooks against violations |
| `Scripts/public-api.mjs` | Public interface against `docs/api` |
| `Scripts/check-reproducible.sh` | Two builds in two directories are byte-identical |
| `Scripts/check-links.sh` | Links between documents |
| `Scripts/check-clean-build.sh` | Test and build from a copy that contains only project files |

## Decisions in the web build

- The toolchain and SDK version come from `.swift-version`. A missing toolchain stops the build.
- Modules use WASI's *reactor* model, because event handlers call into the module after `main` returns.
- The output includes `.gz` copies, made with `gzip -9n` so that builds stay reproducible. Another version of gzip may
  write other bytes.
- Options for WebAssembly are in a generated toolset file, because options on the command line also reach tools that run
  during the build.
- The plugin `ZindariPages` reads the Swift files in a target's `Pages` folder and generates `Page.discovered`. A change
  inside a page does not compile the list again.
- Embedded Swift is the default. It needs `swiftUnicodeDataTables` linked explicitly.

## Reproducibility

Builds of the same source are byte-identical for both SDK variants, and every web check proves it again. This was
tested on one Mac only. See decision 0006.

## Hot reload

`Scripts/dev.mjs` rebuilds an application after each change and then reloads the page. If a build fails, the page stays and
shows the errors. An application with a server of its own is reached through the development server, which adds one script to
each page; the application's cookies, policy and origin check work as usual. It accepts connections from this computer only.

The page starts again after a reload. These are different things and must not be conflated:

| Level | Feasibility |
|---|---|
| Full page reload after a rebuild | Exists |
| Incremental recompilation | SwiftPM provides it |
| Component replacement | Would need separately loadable modules; unproven |
| State-preserving reload | Could serialize signals across a page reload; unproven |

Vite is a candidate for serving and watching files during development. It would stay internal.
