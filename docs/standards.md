# Engineering standards

Use these conventions alongside the [project invariants](../AGENTS.md#non-negotiables) and
[required checks](testing.md#definition-of-done). If code and documentation disagree, check the
affected behavior, tests and supported platforms before changing either.

## Posture

Nanocast supports macOS 27 and later, on Apple silicon only. Use Swift 6 with complete strict
concurrency checking. Prefer modern Apple APIs such as Observation and `SMAppService`. Check the SDK
and compiler used locally and in CI. Every macOS 27 API is available unconditionally, so no
`#available` check or runtime OS-version branch exists. Do not introduce compatibility layers,
migration scaffolding or speculative fallbacks.

Treat deprecated APIs as defects. Replace them in the code you touch when the successor supports
the required behavior. Keep an older call only where a supported system still needs it. Delete
obsolete wrappers once callers have migrated. Do not add speculative compatibility layers.

Carbon has two deliberate capability-gap uses. The global hotkey engine uses `RegisterEventHotKey`
because nothing modern can register a system-wide chord, and `CGEventTap` cannot see a lone modifier
press. `InputSourceSwitcher` uses HIToolbox's TIS APIs because they remain the public mechanism for
enumerating and selecting keyboard input sources. Neither use is inertia, and raw C pointers never
cross an asynchronous actor boundary.

Private SPI is a last resort for a capability no public API offers. Each is bound with `dlsym` in the
one file that uses it, so a macOS without it falls back instead of crashing. SPI that changes a macOS
setting runs only when the user asks and can be reversed: Bluetooth power, the Hyper Key remap, and
`SpotlightShortcut`, which turns off Spotlight's shortcut only through onboarding's Replace Spotlight.

## Architecture and feature organization

Full detail in [architecture.md](architecture.md); the rules a new feature has to satisfy:

- **One folder per feature** under `Nanocast/Features/<Name>/`. Keep small features flat and group
  larger ones by function, such as `WindowManagement/Layouts/` and `WindowManagement/Rooms/`. Within a feature, use `Model/`
  for decisions, `Service/` for effects, `UI/` for views and coordinators, and `Settings/` for panes
  when these divisions help navigation.
- A component that can build and run its tests independently can live under `Packages/`. Keep the
  public API limited to what callers use. The app owns the UI, lifecycle and system access.
- **`Model/` may not import AppKit or SwiftUI.** Everything from the environment is injected: the clock,
  the filesystem, the home directory, the rates table. This is the enforced rule below.
- Follow the [ownership and startup rules](architecture.md#single-owner-core). Keep state with
  the feature that controls its lifetime. Wire app-wide dependencies in `AppCore`.
- A Settings pane lives with its feature. Only a pane no feature owns lives in `Settings/Panes/`.
- Shared visual primitives go in `DesignSystem/`, system shims in `Platform/`. Neither may depend on a
  feature.

Feature work reaches the app through a **coordinator**, called by `AppCore` and by views via
`@Environment`. Confirmation gates live in the coordinator, never in the runner, which is what lets
`ShellCommandRunner` and `SystemActionRunner` stay testable without a UI while the "are you sure?" step
remains unbypassable.

## Naming

A type's suffix says what it _is_. **Semantic correctness comes first**: pick the suffix that names the
responsibility honestly, and add a row here when none of them does. Do not rename a well-named type to
fit the table.

| Suffix        | Means                                                                         |
| ------------- | ----------------------------------------------------------------------------- |
| `Store`       | Owns persisted state and publishes it                                         |
| `Repository`  | File semantics a `Store` does not imply: conflict detection, revision checks  |
| `Coordinator` | A feature's action surface, called by `AppCore` and the palette               |
| `Controller`  | Owns one AppKit window or surface                                             |
| `Presenter`   | Owns presentation policy across surfaces: one-at-a-time, auto-dismiss, fade   |
| `Manager`     | Owns a subsystem's lifecycle _and_ its policy; started from `AppCore.start()` |
| `Service`     | A stateless capability other types call                                       |
| `Provider`    | Supplies values on demand, owning no policy about their use                   |
| `Monitor`     | Watches an external stream and reports changes; owns no policy                |
| `Scanner`     | Reads the filesystem or system state to produce candidates                    |
| `Runner`      | Performs one effectful operation on request                                   |
| `Launcher`    | An `NSWorkspace.open` wrapper specifically                                    |
| `Center`      | The Carbon registration layer specifically                                    |
| `Access`      | One surface's raw platform reads, shared so its walkers cannot disagree       |
| `Session`     | Transient state for one in-progress interaction                               |
| `State`       | Shared observable state that persists nothing itself                          |
| `Catalog`     | Pure static namespace over a built-in list                                    |
| `Index`       | A searchable collection, rebuilt as its inputs change                         |
| `Engine`      | A pure evaluator: input → output                                              |
| `Policy`      | A pure decision: no state, no effects                                         |
| `Remapper`    | Keeps one HID key mapping on every matching device, including later arrivals  |
| `Lock`        | Holds a cross-process exclusive claim that the kernel frees on exit           |
| `Link`        | One process's typed line to another of this app's processes                   |
| `Mirror`      | Keeps two processes' copies of shared state in step                           |
| `Library`     | Another process's collection, read locally and changed through its owner      |

Use `Manager` for a type that owns both lifecycle and policy. For example, `ClipboardManager` owns
polling, capture policy and the paste handshake. `HotKeyManager` persists bindings and drives Carbon
registration and double-tap dispatch. Check whether `Store`, `Monitor` or `Coordinator` describes
the responsibility more precisely.

`Registry` and `ViewModel` are retired: a static table is a `Catalog`, shared app state is a `State`.
SwiftUI-layer names (`View`, `Screen`, `Card`, `Row`, `Sheet`) are a separate vocabulary and are not
governed by this table.

### Files

- One top-level type per file, named for it. A `View` file is named for its view; a namespace `enum` for
  the namespace.
- Private nested helpers are free to be named for their job; the table governs top-level types only.
- `*.generated.swift` is emitted by a script in `Scripts/` and never hand-edited.

## Swift style

Match the surrounding code. Beyond that:

- **Early returns over nesting.** A `guard` at the top beats an `if` wrapping the body.
- `let` unless mutation is needed. No abbreviations in names: `index`, not `idx`.
- Use names that make the purpose of a value or operation clear. Split functions when their
  responsibilities can be understood and tested separately.
- Keep views declarative. Put business decisions in the feature's existing model, store or
  coordinator. Keep transient presentation state local to the view.
- Prefer composition over a long `body`. Extract a subview before extracting a `@ViewBuilder` helper.
- Errors surface through `DialogController` (something the user must acknowledge) or
  `MessageHUDController` (something transient). Never a `print`, never a silent `try?` on a path the user
  cares about.
- Diagnostics go through `Logger` with a per-subsystem category, and timings through
  `Platform/Signposts.swift`. Neither is a substitute for the other.
- Remove code made obsolete by the change after checking callers, stored data and supported systems.

## Concurrency and lifetime

- Keep UI and app state on `@MainActor`. Use synchronous calls for short operations. Preserve callback
  return values and event ordering. The compiler default stays `nonisolated`, so write `@MainActor`
  on a type unless there is a reason not to.
- Prefer structured concurrency when work is asynchronous. Move blocking I/O and expensive computation
  off the main actor. `SWIFT_APPROACHABLE_CONCURRENCY` is on, so a `nonisolated` async function runs on
  its caller's actor. Mark one that must leave it `@concurrent`.
  Reserve `Task.detached` for independent work with explicit lifetime and cancellation handling.
- Prefer the owner's existing isolation. Introduce a dedicated actor only when concurrent access
  to mutable state requires independent isolation. Avoid unnecessary actor hops and preserve event
  ordering across suspension points.
- Use `Sendable` for model values shared across isolation boundaries and `sending` for exclusive
  ownership transfer. Protect small shared state with `Mutex`, which the compiler can check, before
  reaching for `@unchecked Sendable` or `nonisolated(unsafe)`. Use those only with a written reason,
  and never for convenience.
- Prefer compiler-enforced actor isolation. Use `MainActor.assumeIsolated` only when a synchronous
  callback guarantees main-actor execution and that guarantee cannot be expressed statically.
  Document the guarantee.
- Long-lived service tasks are stored and cancelled in `stop()` or `deinit`; SwiftUI `.task` follows
  the view lifetime. Every long-lived task has an owner and teardown.
- Cancellation is cooperative. Propagate it to detached or callback-backed work owned by the caller;
  do not swallow `CancellationError` as an ordinary failure or cancel shared work for one waiter.
- An `await` permits state to change. Before applying a result that can become obsolete, revalidate
  cancellation, operation identity and destination after suspension and at the mutation boundary.
- A continuation completes exactly once across success, failure and cancellation. Handle cancellation
  without leaving a waiter suspended, resuming twice or leaking owned producer work.
- Block observers go through the RAII `NotificationToken` (`Platform/NotificationToken.swift`), not a
  bare `addObserver` plus removal in `deinit`.
- A child process is started with `runObservingExit()` (`Platform/Processes/ProcessExit.swift`) and awaited
  through the `ProcessExit` it returns, never `waitUntilExit()`: that spins the calling thread's run
  loop, which on a GCD thread can miss the exit and block forever.
- Use `[weak self]` where a closure or task would form a cycle or retain its owner beyond the intended
  lifetime. Strong capture is valid for intentional bounded work; `[unowned self]` needs a guaranteed
  lifetime. Unwrapping weak `self` before a long suspension still retains it until the work finishes.
- `DispatchQueue.main.async` is not a fix for an ordering problem. If order matters, make it explicit.
- `ClipboardStore` uses `isolated deinit` for its SQLite teardown: the idiom to copy for a resource that
  must be torn down on its actor.

Two gotchas worth knowing before they cost an afternoon:

- **`withContinuousObservation` reports its first event one main-actor turn late.** A change made in that turn shows only as a new value in the first event. `observeChanges(of:onChange:)` (`Platform/ObservationChanges.swift`) compares the first read against the value at registration, so use it to react to a change outside a view, and store the token it returns. `AppCore.track` is the shape to copy. A debounced reaction keeps the one-shot `withObservationTracking` instead, because tracking stops until the next save re-arms it. `SettingsFileRepository` does this.
- **A signpost interval leaks if the wrapped work throws.** The `.end` emit is skipped on the throw path
  unless it is in a `defer`. `Signposts.interval` already does this.

### Observation

Use `@Observable` for UI state rather than `ObservableObject` or `@Published`:

- `@ObservationIgnored` on memo caches and lazily-built collaborators. Without it, reading a memo
  registers a dependency and the view re-renders on its own cache fill.
- Never write a type annotation on `@Environment` for an `@Observable` type; the macro resolves the
  keyless overload by type, and an annotation changes which overload is chosen.
- **The compiler is blind to a missed injection site.** A view reading `@Environment(AppSettings.self)`
  from a hierarchy nobody injected into compiles and traps at runtime, so check the injection when adding
  a new hosting view.
- `swiftc -parse` does not expand macros. Use `-typecheck` when checking an `@Observable` type standalone.

## Performance and memory

- **Memory.** Stay under 100 MB of resident memory, always. No feature is worth going over. Memory
  returns to baseline after the palette closes.
- Keep launch work small. Defer optional work until first use when possible. Preserve the order of
  startup operations that depend on one another.
- Avoid repeated work on the palette's summon and render paths.
- Release resources when their owner stops. Check callbacks and long-lived tasks for retain cycles.

Beyond that:

- **Measure before optimising, and measure before caching.** The app already caches what should be
  cached; a new cache needs a number, not an intuition. [testing.md](testing.md) has the recipes.
- Avoid repeated work and needless allocation in loops that run per keystroke or per row.
- Prefer a cheaper data structure to a cache over an expensive one.
- Do not add an abstraction to make something faster later.

## Simplicity and maintainability

- Prefer the simplest correct solution. Keep unrelated cleanup out of the change.
- Add an abstraction when it reduces complexity or makes a real effect testable. A single conformer
  can be enough for a useful protocol.
- Preserve behavior outside the request, including compatibility with existing data and supported
  versions of macOS.

## Comments

Prefer one-line comments under 100 characters. Explain constraints or invariants a reader cannot
infer from the code. Use multiple lines only when needed to document a public contract or safety
requirement. Keep useful explanations accurate as the code changes. Avoid narrating the code or
its change history.

## Accessibility

Every custom control carries a label and the traits that describe it. The palette is an entirely custom
control surface, so nothing comes for free — a row, a keycap chip, a menu row and a dialog button all
need saying explicitly. Adding it as the view is written costs a line; retrofitting it costs a rewrite.

## Language

Nanocast is English only. It ships no string catalog and no translations.

- Write UI text as a plain string literal. Do not add `String(localized:)`, `LocalizedStringResource` or a `.xcstrings` catalog.
- A count picks its form in place: `count == 1 ? "1 item" : "\(count) items"`.

## What is actually checked

The required checks live in [testing.md](testing.md#definition-of-done). Use your judgment for
anything else and explain the decision in the PR if the reason is unclear.
