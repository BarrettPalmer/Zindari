# Benchmarks

In a comparison with Solid, Vue, React and plain JavaScript, updating one row costs the same. Mounting, list changes and
updating every row are slower than in Solid: mounting 10,000 keyed rows takes 37 ms against 8 ms. About 11 ms of that is
code the browser has not optimized yet. **Zindari makes no claim to be faster than JavaScript frameworks.**

The rest of this page measures Zindari alone, with a runner that needs only this repository.

## Environment

2026-12-23. Apple M1 Max, 64 GB, macOS 27.0, Chrome 159.0.8154.113 headless, Swift 6.4.4, `-Osize`.

The machine was **heavily loaded** by other work (load average 87), so timings are indicative only. Timings are
rounded to 0.1 ms by the browser.

## Download size

`Examples/Tasks`, in bytes. The JavaScript runtime adds 11,620 (gzip 4,710).

| SDK | Raw | gzip | Brotli |
|---|--:|--:|--:|
| Embedded | 181,258 | 75,727 | 63,095 |
| Full | 5,658,300 | 1,649,191 | 1,161,639 |

## Rows

Measured before dynamic content was added. 

Medians in milliseconds over 7 page loads with 25 updates each. *Handler* is the synchronous click. *Layout*
adds forced style and layout. Mount excludes download and compilation.

| Rows | SDK | Operation | Handler | Handler + layout | DOM mutations |
|--:|---|---|--:|--:|--:|
| 1,000 | Embedded | Mount | 5.7 | – | – |
| 1,000 | Embedded | Update one | <0.1 | 0.4 | 1 |
| 1,000 | Embedded | Update all | 1.4 | 4.6 | 1,000 |
| 1,000 | Full | Mount | 11.9 | – | – |
| 1,000 | Full | Update one | <0.1 | 0.4 | 1 |
| 1,000 | Full | Update all | 1.8 | 5.1 | 1,000 |
| 10,000 | Embedded | Mount | 28.7 | – | – |
| 10,000 | Embedded | Update one | <0.1 | 3.9 | 1 |
| 10,000 | Embedded | Update all | 12.5 | 45.3 | 10,000 |
| 10,000 | Full | Mount | 45.4 | – | – |
| 10,000 | Full | Update one | 0.1 | 3.8 | 1 |
| 10,000 | Full | Update all | 16.4 | 48.8 | 10,000 |

The mutation counts are exact and do not depend on load.

## Reproduce

```sh
for rows in 1000 10000; do for sdk in embedded full; do
  Scripts/build-web.sh Benchmarks/Rows Rows$rows $sdk
done; done
node Tests/Browser/benchmark.js
```

## Not measured yet

Nuxt and Next.js applications, time to interactive, navigation,
server throughput and rebuild time.
