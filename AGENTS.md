# Nanocast

Nanocast is a native macOS menu-bar launcher built with SwiftUI and AppKit. It runs as an accessory
with no Dock icon and has no third-party dependencies. It supports macOS 27 and later on
Apple silicon only, and requires Swift 6 with complete strict concurrency checking.

## Working in this checkout

Start with the affected code, its tests and the [feature invariants](docs/README.md#features).
Check the current project, manifests and scripts before using commands from an earlier checkout.
Keep the change focused on the requested behavior.

| When working on                                                        | Read the relevant sections of                 |
| ---------------------------------------------------------------------- | --------------------------------------------- |
| Ownership, processes or [source layout](docs/architecture.md#the-tree) | [Architecture](docs/architecture.md)          |
| Swift APIs, concurrency, naming or comments                            | [Engineering standards](docs/standards.md)    |
| Views, appearance or icons                                             | [UI](docs/ui.md)                              |
| Building, running or generating data                                   | [Development](docs/development.md)            |
| Tests and verification                                                 | [Testing](docs/testing.md#definition-of-done) |
| Packaging or shipping, including the Homebrew cask in `Casks/`         | [Release](docs/release.md)                    |

Always use the modern Apple API. Every macOS 27 API is available unconditionally, so write no
`#available` check or OS-version branch. Verify an API against the SDK used by the build and CI.
A deprecated API is a defect. Migrate call sites directly: no wrapper for an old spelling, migration
scaffolding, compatibility layer, Intel slice or speculative fallback. Carbon is the deliberate
exception, see [platform choices](docs/standards.md#posture).

## Non-negotiables

- **Ownership.** `AppCore` wires shared services in the main app and Settings. Keep feature state
  with the coordinator, store or session that owns its lifetime. Route feature actions through
  the coordinator. Do not create competing singletons.
- **Processes.** Only Nanocast code runs in a `ProcessRole` with the app's privacy grants, Keychain
  items and preferences. Other processes link only to the main app. A store that Settings writes
  outside `UserDefaults` needs a `SharedDomain` to prevent stale writes from the main app.
  See [Processes](docs/architecture.md#processes).
- **Models.** Keep AppKit, SwiftUI and Cocoa out of feature models, including nested `Model/`
  folders, and pure packages. Inject environment inputs such as the clock and rates. Keep the
  purity check in `.swiftlint.yml` covering these files when moving them.
- **Concurrency.** Prefer existing isolation. Keep short UI work synchronous on `@MainActor` and
  preserve callback ordering. The compiler default is `nonisolated`, so write `@MainActor` on a type.
  Approachable concurrency is on, so a `nonisolated` async function runs on its caller's actor. Mark
  one that blocks or computes `@concurrent`. Introduce a dedicated actor only when concurrent access
  to mutable state requires independent isolation.
  Give tasks an owner and handle cancellation and teardown. After suspension, recheck cancellation,
  operation identity and destination where they can change.
  See [Concurrency and lifetime](docs/standards.md#concurrency-and-lifetime).
- **Settings.** Decide separately whether each preference belongs in
  [backups](docs/features/backup.md#invariants) and [settings.json](docs/features/settings-file.md#adding-a-setting).
  Neither may grant a capability: `clipboardTextSearchEnabled` stays out of both. Only mirrored
  preferences get a `SettingsFileKey` and a binding in `SettingsFileSchema`. Keep content and
  machine-specific state out of the settings file.
- **Networking.** Use a private `.ephemeral` session with `urlCache = nil`. Never use
  `URLSession.shared`. Add storage, retries or refresh logic only when the feature needs them.
- **Launcher.** Use `AppEntry.Kind` for sections and visibility categories. Never infer them from
  an entry ID. `SettingsTab.ownedCommands` determines which pane lists a command.
- **Appearance.** Use `Theme.swift` for design tokens. Preserve existing dark values unless the task
  changes Dark. Do not edit `DesignSystem/Scrolling/EdgeDissolve.swift` or `ThinScrollbar.swift`.
- **Dialogs.** Use `DialogController` for questions and `HUDPresenter` for reports. Settings panes
  use SwiftUI's `confirmationDialog` or `alert` as sheets. Never use `NSAlert` or system popovers.
- **Data.** Key persisted state by `Bundle.main.bundleIdentifier` so Nanocast Dev stays separate
  from the installed app. Follow each feature's recovery requirements.
- **Generated files.** Regenerate `*.generated.swift` with the
  [owning scripts](docs/development.md#generated-data). Never edit them by hand.

## Conventions

- Choose [names](docs/standards.md#naming) that describe each responsibility.
- Prefer [one-line comments](docs/standards.md#comments) under 100 characters. Explain non-obvious
  constraints or invariants. Use multiple lines only when a public contract or safety requirement
  needs more explanation.
- Nanocast is English only. Write user-facing text as plain literals, never `String(localized:)` or a
  string catalog. See [Language](docs/standards.md#language).
- Use `IconTile` for every symbol icon. Follow the [icon pack](docs/ui.md#icon-pack) for symbols and
  tints.
- Xcode owns signing and packaging. Keep `Nanocast.xcodeproj` and `Package.swift` in sync for
  targets, resources and dependencies. Both discover Swift files in their target folders.
- Use Swift Testing with isolated fixtures. Keep unit tests away from shared defaults, the general
  pasteboard and real app paths. [UI automation](docs/testing.md#end-to-end-ui-tests) runs separately.

## Before you finish

Follow the [definition of done](docs/testing.md#definition-of-done) for the changed files. App,
package, test and build input changes require the full suite and `./Scripts/lint.sh` on the final
inputs. The test action builds Debug. Check for new warnings. Keep `build/DerivedData` for normal
builds and reuse results only when the relevant inputs match.

Check documentation and tooling changes directly. Update any docs made inaccurate by the change.

Fold the change into the fork commit it belongs to, without asking: `git commit --fixup=<commit>`, then
`GIT_SEQUENCE_EDITOR=true git rebase -i --autosquash <snapshot>`, where `<snapshot>` is the
`Rename upstream <sha> to Nanocast` commit. A new feature gets its own `feat` commit. Pushing stays
with the human.
