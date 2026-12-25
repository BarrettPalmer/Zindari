# Licenses

## Zindari

**Undecided, by the owner's choice.** Do not assume that Zindari will be open source, and do not add a `LICENSE`
file or license headers. Until the owner decides, nobody else has permission to use this code.

## Third-party code in built applications

A Wasm file produced by Zindari contains parts of:

| Component | License | Status |
|---|---|---|
| Swift standard library | Apache-2.0 with Runtime Library Exception | The exception covers compiled output |
| wasi-libc and the code it bundles | Several permissive licenses | **To verify** before release; notices may be required |
| Unicode data tables | Derived from Unicode data | **To verify** before release |

## Third-party code in built servers

A server that uses the Hummingbird adapter contains Hummingbird and packages it needs. All are Apache-2.0 and listed in
[DEPENDENCIES.md](DEPENDENCIES.md). Apache-2.0 requires passing on license texts and notices; the exact set, including
that of BoringSSL, is **to verify** before release.

A server that uses the PostgreSQL adapter also contains postgres-nio, which is MIT and requires passing on its notice.

## Development tools

Playwright is Apache-2.0 and is not distributed with Zindari.

## Provenance

Zindari's source is original. Projects that inspired its design are listed in [RESEARCH.md](RESEARCH.md); none of
their source is included.
