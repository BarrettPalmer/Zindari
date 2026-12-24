# Research

Findings behind Zindari's architecture. Production work uses these documents, not the reference sources, which
live outside this repository (see `AGENTS.md`).

Start with `ARCHITECTURAL_RECOMMENDATIONS.md`.

| Document | Question |
|---|---|
| `FRAMEWORK_ANALYSIS.md` | What does each framework do well and badly? |
| `FEATURE_MATRIX.md` | Which framework offers what? |
| `LANGUAGE_ANALYSIS.md` | What does Swift gain and lose against other languages? |
| `COMPILER_ANALYSIS.md` | What should happen at compile time? |
| `RUNTIME_ANALYSIS.md` | Memory, lifecycle, scheduling, errors, concurrency |
| `REACTIVITY_ANALYSIS.md` | How do changes find their dependents? |
| `RENDERING_ANALYSIS.md` | How do changes reach the screen? |
| `WEBASSEMBLY_ANALYSIS.md` | How does Swift work in a browser? |
| `SERVER_ANALYSIS.md` | What should the server build on? |
| `BUILD_SYSTEM_ANALYSIS.md` | Builds, discovery, hot reload |
| `NATIVE_PLATFORM_ANALYSIS.md` | How could native rendering work? |
| `PERFORMANCE_ANALYSIS.md` | What did we measure? |
| `HYDRATION_PROTOTYPE.md` | Can the browser take over HTML from the server? |
| `KNOWN_LIMITATIONS.md` | What is unproven or blocked? |
| `RESEARCH_SOURCES.md` | Versions, commits, links |

## Evidence labels

| Label | Meaning |
|---|---|
| **S** | Read in the source or official documentation, at the version in RESEARCH_SOURCES.md |
| **M** | Measured or tried by us |
| **K** | Background knowledge, not checked in this pass. Verify before relying on it |

The research was time-boxed to decisions that affect the first prototypes. It is not a full audit of any
project.
