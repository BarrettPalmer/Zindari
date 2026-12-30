# Security

## Reporting

Report vulnerabilities privately to the repository owner, never in an issue.

## In place

| Measure | Enforcement |
|---|---|
| Text is written with `textContent` only | Architecture check and browser test |
| No `eval` or HTML parsing in the runtime | Architecture check |
| Content security policy in the page template; inline scripts are blocked | Browser tests fail on reported violations |
| Request identifiers, limited request content, hidden error details, headers that cannot be injected | Server tests |
| Endpoints refuse content that is not `application/json`, which a form on another website cannot send unasked | Server and browser tests |
| Text and data in rendered pages cannot become markup; pages cannot be framed and are not stored | Server and browser tests |
| Requests from other websites cannot change anything, and safe headers are on every response; both without any setup | Server and browser tests |
| Session identifiers have 256 random bits, change at every login, and are invisible to scripts | Server and browser tests |
| Login codes last 10 minutes and work once, only in the browser that asked, with 5 attempts and 5 codes per address and hour. Stored codes are hashed | Server, adapter and browser tests |
| Requests are cancelled after a time limit, and incomplete content is never taken for complete | Server and adapter tests |
| Values never become part of a query's text; connections to a database are encrypted and checked unless the address says otherwise | Adapter tests |
| Stored sessions contain only a hash of the identifier | Adapter tests |
| The container runs without root and without a compiler | `Scripts/check-container.sh` |
| A web build that contains ZindariServer fails | `Scripts/build-web.sh` |
| Swift 6 data-race checking | Compiler |
| No third-party packages in browser applications | [DEPENDENCIES.md](DEPENDENCIES.md) |

The page policy allows `wasm-unsafe-eval`, which is needed to compile WebAssembly. It does not allow
JavaScript `eval`. A policy in a `<meta>` tag cannot set `frame-ancestors`; deployments must send that header.

## Required of future work

- Client and server are separate targets. The build check knows only ZindariServer, so a target with secrets must depend
  on it, or stay out of the client in another way.
- Everything in a Wasm file is public. Never put a secret in client code.
- The server validates all input, whatever the client did.
- Other cookies than the session's also need `HttpOnly`, `Secure` and `SameSite=Lax`.
- Handlers check what a user may do, for each value in the address. Other kinds of login than
  `LoginCodes` need a limit on attempts.
- Untrusted HTML needs an explicitly named type and a vetted sanitizer.
- Cryptography comes from swift-crypto or the platform.
- Logs never contain secrets or full request bodies by default.
