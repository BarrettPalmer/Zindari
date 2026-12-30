# Coding standards

**The only coding standards document.** People, Claude Code, Codex and any other agent follow it. Other files link
here and never repeat it. `Scripts/check.sh` reads its limits, folders, modules, abstractions and required documents
from the tables below, so changing a table changes what is enforced. Such a change needs the owner's review.

## Limits

| Limit | Maximum |
|---|---|
| File lines | 300 |
| Type lines | 200 |
| Function lines | 40 |
| Function nesting | 4 |
| Function parameters | 6 |
| Comment lines in a row | 3 |
| Documentation lines in a row | 8 |
| Repeated tokens | 70 |

Lengths count from the opening to the closing brace. Structures, classes, enumerations, protocols and extensions are
types; methods and initializers are functions. Aim for functions of 30 lines, and leave early with `guard`.

## Folders

| Folder | Contents |
|---|---|
| Sources | Framework modules, one folder each |
| Plugins | Tools that SwiftPM runs while it builds an application, one folder each. They never become part of it |
| Adapters | Modules of the adapter layer. Each is a package of its own, so that only its users download what it needs |
| Runtime | Browser runtime, the only shipped JavaScript |
| Tests | One folder per module, named after it and ending in `Tests`; `Browser` holds browser tests |
| Examples | Applications, Swift only |
| Benchmarks | Applications that are measured, Swift only |
| Scripts | Build and checks |
| docs | Decisions, research and the recorded public API |
| .github | Continuous integration |
| .claude | Claude Code hooks |
| .codex | Codex hooks |

## Modules

| Module | Layer | May import |
|---|---|---|
| ZindariModels | shared | none |
| ZindariRouter | shared | ZindariModels |
| ZindariSignals | shared | none |
| ZindariUI | shared | ZindariRouter, ZindariSignals |
| ZindariNetworking | shared | ZindariModels, ZindariRouter, ZindariSignals |
| ZindariWeb | client | ZindariUI, ZindariNetworking, CZindariWebBridge |
| ZindariServer | server | ZindariModels, ZindariRouter, ZindariUI |
| ZindariHummingbird | adapter | ZindariServer, Foundation, Hummingbird, HTTPTypes, NIOCore |
| ZindariPostgres | adapter | ZindariServer, Foundation, Logging, NIOSSL, PostgresNIO |
| CZindariWebBridge | bridge | none |
| ZindariPages | build | Foundation, PackagePlugin |
| ZindariPageList | build | Foundation |

A module may import only what its row lists. That includes Foundation and platform frameworks. Layers restrict what a
row may list:

- **shared** imports shared modules. It must work on every platform.
- **client** imports shared, client and bridge modules, never server code.
- **server** imports shared and server modules, never client code. It holds everything secret.
- **adapter** is the only layer that may import a database driver, network client or other external package. It
  imports shared and server modules, and implements a protocol that one of them owns. Other code uses the protocol.
- **bridge** is a boundary in C and imports nothing.
- **build** runs on the developer's computer during a build. It may import only Foundation and PackagePlugin, and no
  other module may import it.

## Abstractions

| Protocol | Module | Responsibility |
|---|---|---|
| Model | ZindariModels | Converts a value to and from JSON |
| ModelObject | ZindariModels | Describes the named fields of a model |
| RouteParameter | ZindariRouter | Converts a value to and from one part of an address |
| SessionStore | ZindariServer | Remembers who is logged in |
| LoginCodeStore | ZindariServer | Remembers codes that were sent to prove an address |
| EmailSender | ZindariServer | Delivers email |
| Component | ZindariUI | Describes a reusable piece of interface |
| RenderHost | ZindariUI | Displays elements on one platform |

Every protocol in `Sources` has a row, and each responsibility has one protocol. Before adding one, extend an existing
one. Add a protocol for a second implementation or an external service, not in advance. A type that only forwards calls
to another type is not an abstraction; remove it.

## Naming

- Follow the Swift API Design Guidelines.
- Swift files are `UpperCamelCase` and named after their main type or topic. Test files end in `Tests`.
- Types are nouns. Functions with side effects are verbs. Booleans read as assertions: `isStale`.
- No vague names: Manager, Helper, Util, Common, Misc.
- No abbreviations such as `btn`, `msg`, `idx`, `ctx` or `cfg`. Established ones such as `id`, `url` and `utf8` are
  fine.
- The project is Zindari, and its command and packages are `zindari`.

## Comments

Code explains what it does. A comment explains what code cannot: a constraint, a decision, or why something is safe.

- Public declarations have a documentation comment unless the name says everything.
- Allowed: `///` documentation, `//` on its own line, and `// MARK:`.
- Not allowed: block comments, comments after code, disabled code, TODO or FIXME, comments that repeat the name of a
  declaration, and notes about who or what wrote the code. Unfinished work belongs in `ROADMAP.md`.

## Errors

- Recoverable failures throw. Programming errors trap with a message starting `Zindari:`.
- No force unwrap, `try!` or implicitly unwrapped optionals.
- Never discard an error silently: no empty `catch`, and `try?` needs a comment that explains why.

## Dependencies and duplication

- Look for existing code first. Repeated code becomes one function once it has one meaning.
- A new package needs the owner's approval and a row in [DEPENDENCIES.md](DEPENDENCIES.md).
- `public` is a commitment. It needs an entry in [PUBLIC_API.md](PUBLIC_API.md). `docs/api` records the exact
  interface; run `node Scripts/public-api.mjs --update` only for an intended change.

## Concurrency and memory

- Swift 6 language mode everywhere.
- `nonisolated(unsafe)`, `@unchecked Sendable` and unsafe pointers need a comment proving safety.
- Whoever creates a root `Scope` disposes it.

## Tests

- Every behaviour change has a test that would fail without it.
- Test through public API; use `@testable` only for wire formats and similar internals.
- Platform-independent logic is tested natively, browser behaviour in real browsers.
- Never disable, skip or loosen a test to make a build pass.

## Formatting

`swift format` with the committed configuration, in strict mode. JavaScript uses two-space indentation, has no
dependencies in `Runtime`, and never interprets strings as markup or code.

## Required documents

| Document | Purpose |
|---|---|
| README.md | Introduction |
| VISION.md | Goals and principles |
| AGENTS.md | Agent instructions |
| CLAUDE.md | Entry point for Claude Code |
| ARCHITECTURE.md | Structure and update path |
| CODING_STANDARDS.md | This document |
| SECURITY.md | Security requirements |
| ROADMAP.md | Phases and current work |
| PUBLIC_API.md | Interface commitments |
| REACTIVITY.md | Reactive engine |
| RENDERING.md | Rendering |
| BUILD_SYSTEM.md | Scripts and builds |
| SERVER_ARCHITECTURE.md | Server plan |
| BENCHMARKS.md | Measurements |
| DEPENDENCIES.md | Selected and rejected packages |
| LICENSES.md | License status |
| CONTRIBUTING.md | Setup and hook approval |
| FEATURE_MATRIX.md | Feature status |
| RESEARCH.md | Research overview |
| docs/decisions/README.md | Decision index |
| docs/research/README.md | Research index |

The owner keeps some documents out of Git through `.gitignore`. Those are local: they are checked where they exist, and
a fresh checkout passes without them. Every other document in the table must exist.

## What is enforced

| Rule | Automatic | Needs review |
|---|---|---|
| Limits | All for Swift; file and function lines for JavaScript | |
| Folders | Unknown folders, file and test names, JavaScript in applications | Whether a file is in the right place |
| Modules | Every import, the layer rules, unlisted modules, adapters outside their folder | Whether a boundary makes sense |
| Adapters | External imports outside the adapter layer | Whether the protocol hides the service well |
| Abstractions | Unlisted protocols, repeated responsibilities, repeated public type names, types that only forward | Two abstractions with one purpose but different wording |
| Naming | Case, vague names, listed abbreviations, the former project name | Whether a name is clear and correct |
| Comments | Every item under "Not allowed" | Whether a comment is true, useful or missing |
| Errors | Traps, force unwraps, empty `catch`, unexplained `try?` | Whether an error is handled well |
| Duplication | Identical runs of tokens | Similar code with other names |
| Dependencies | Undeclared packages, paths outside the repository | Whether a package is justified |
| Public interface | Every change to it, except in adapters and in code that exists only for WebAssembly | Whether the change is good |
| Safety | Unexplained unsafe constructs, secrets with a known format | Unsafe pointers, whether an explanation is right, other secrets |
| Tests | Disabled, focused and skipped tests | Whether tests cover the change |
| Formatting | All for Swift | JavaScript |
| Documents | Presence, links, copies of this file in agent instructions | Whether they are correct |

The checks read source with patterns, not a compiler. Unusual formatting can mislead them, so review still matters.
