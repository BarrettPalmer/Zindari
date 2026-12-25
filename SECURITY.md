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
- Cookies default to `HttpOnly`, `Secure` and `SameSite=Lax`. State-changing cookie-authenticated requests
  need CSRF protection.
- Untrusted HTML needs an explicitly named type and a vetted sanitizer.
- Cryptography comes from swift-crypto or the platform.
- Logs never contain secrets or full request bodies by default.
