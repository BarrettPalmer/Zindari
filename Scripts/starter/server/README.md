# Starter

A Zindari application with a server. The server renders the page, and the browser takes it over.

| File | Contents |
|---|---|
| `Sources/StarterShared` | The page and the endpoint, used by both sides |
| `Sources/StarterClient` | Starts the application in the browser |
| `Sources/StarterServer` | Answers the page and the endpoint |
| `Tests/StarterServerTests` | Native tests of the server |

<!-- build -->

## Run

In the same shell, after the build, start the server and open <http://127.0.0.1:8080>. `PORT` chooses another port.
The server needs a proxy in front that provides HTTPS before others can use it.

```sh
swift run StarterServer
```

While developing, `node "$ZINDARI/Scripts/dev.mjs" . StarterClient StarterServer` instead builds, runs and reloads
after each change.
