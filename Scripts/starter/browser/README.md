# Starter

A Zindari application that runs in the browser.

| File | Contents |
|---|---|
| `Sources/Starter/Main.swift` | The page, and the start of the application |
| `Sources/Starter/Counter.swift` | A component with a button |
| `Tests/StarterTests` | Native tests |

<!-- build -->

## Run

In the same shell, after the build, serve the web files and open <http://127.0.0.1:8000>. `PORT` chooses another port.

```sh
python3 -m http.server "${PORT:-8000}" --bind 127.0.0.1 --directory dist/Starter-embedded
```

While developing, `node "$ZINDARI/Scripts/dev.mjs" . Starter` instead builds, serves and reloads the page after
each change.
