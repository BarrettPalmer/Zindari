# Reactivity

Conceptual reference: SolidJS. The implementation is original.

## Algorithm

Push invalidation, pull evaluation:

1. Writing a signal compares old and new values. Equal values stop here.
2. A change raises the signal's version and marks everything downstream *possibly stale*, scheduling effects.
3. Before rerunning, a stale node refreshes its dependencies in the order it read them and compares versions.
   It reruns only if one really changed.

A computed value that produces an equal result keeps its version, so nothing downstream reruns. Diamonds
update once and never expose inconsistent intermediate values.

Dependencies are recorded afresh on each run. Unchanged ones are reused without allocation, and dropped
ones are unlinked in constant time.

## Semantics

| Topic | Rule |
|---|---|
| Timing | Effects run synchronously when the outermost batch, or a lone write, completes |
| Order | Creation order within a pass; effects triggered by effects run in the next pass |
| Reads in a batch | Always current, including computed values |
| Writes in effects | Allowed; they settle before the original write returns |
| Writes in computed values | Trap |
| Circular computed values | Trap |
| Effects that never settle | Stopped after 100 passes and reported to `onError` |
| Thrown errors | Go to the nearest enclosing `onError`; without one the program stops |
| Effects after an error | Stay subscribed and can recover |
| Reads after disposal | Computed values recompute on every read, so they are never stale |

Traps mark programming errors for which no correct value exists.

## Memory

Nodes reference each other strongly, and `Scope.dispose()` breaks the cycles. This avoids unsafe pointers and
weak references. The cost: **a root scope that is dropped without `dispose()` leaks.**

## Concurrency

Each graph belongs to one concurrency domain. Its types are not `Sendable`, so Swift 6 rejects sharing it. A
server can create one runtime per request without locks.

## Known limits

- The first evaluation of a very long chain of computed values recurses once per link and can exhaust the
  stack. So does refreshing it. Only invalidation is iterative. A chain of 500 is tested on macOS.
- Writing a value and then its original value inside one batch still reruns dependents.
- There are no nested reactive stores or async values.
