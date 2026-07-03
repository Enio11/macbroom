# MacBroom — macOS debloat & performance tool — Design

- **Date:** 2026-07-03
- **Status:** Approved (design), pending implementation plan
- **Working name:** `macbroom` (final name TBD — does not block anything)
- **Inspiration:** [privacy.sexy](https://github.com/undergroundwires/privacy.sexy) — we reuse the *concept* (data-driven catalog → reversible actions), not the code or its AGPL license.

## 1. Purpose

A tool to **declutter and speed up macOS** for people whose Macs are slow or freezing.
It diagnoses what is weighing the machine down, then applies safe, reversible cleanup /
tuning actions.

The reference project (privacy.sexy) is focused on **privacy & security hardening** and has
almost **no performance/debloat content** for macOS — that gap is the opportunity this
project fills.

## 2. Decisions (locked)

| Topic | Decision |
| --- | --- |
| **Audience** | Everyone, in layers. **v1 = CLI** (the engine); a GUI for non-technical users comes in **phase 2**. |
| **Form factor (v1)** | CLI. The CLI is the solid, testable engine that a future GUI wraps. |
| **Scope (v1)** | All four categories: (1) safe cleanup, (2) startup & background, (3) uninstall bloatware, (4) diagnostics/report. |
| **Safety net** | **Complete**: dry-run + backup + undo + confirmation + risk levels. Non-negotiable. |
| **Stack** | **Swift (native)**. Catalog in YAML. Future GUI in SwiftUI. |
| **Catalog power** | **Closed strategies only** — no arbitrary shell in YAML (keeps backup/undo guaranteed). |
| **License / model** | **Open source, MIT** (free; community can contribute catalog actions). |
| **Language** | **Bilingual EN + PT**, i18n from the start; auto-detect system language. |

## 3. Architecture (approach C — hybrid)

The engine is a **pure Swift library** (`MacBroomKit`) that knows nothing about any UI.
The CLI (v1) and the SwiftUI GUI (phase 2) are just clients of it.

```
Interfaces (clients):  CLI (v1)  ·  GUI SwiftUI (phase 2)
        │ uses
MacBroomKit (Swift library — the "engine")
  • ActionCatalog   — loads and resolves actions
  • Action (protocol) — preview / apply / revert
      ├─ DeclarativeAction (from YAML, via a closed set of strategies)
      └─ NativeAction       (Swift module)
  • SafetyKit   — dry-run · backup · undo · confirmation
  • Diagnostics — native "x-ray" (CPU / RAM / disk / boot / bloatware)
  • Journal     — on-disk record of what was done (enables cross-session undo)
  • i18n        — EN / PT strings
        │ reads
Catalog (data, versioned in git):  actions/*.yaml
```

**Rationale**

- `MacBroomKit` is a pure, testable library — the whole suite runs with no UI. The phase-2
  GUI plugs into the same library with zero rewrite.
- The catalog is separate from the engine — contributors edit `actions/*.yaml` without
  touching Swift (the privacy.sexy ergonomic).
- `SafetyKit` sits at the center: every action — declarative or native — passes through the
  same dry-run/backup/undo flow. Safety is neither optional nor duplicated.
- `Journal` persists to disk so `undo` works in a later session, days after the change.

## 4. The Action model (core of approach C)

Every action — from YAML or native Swift — implements one protocol, so the rest of the
system does not need to know its origin:

```swift
protocol Action {
    var id: String { get }              // e.g. "clear-user-caches"
    var risk: RiskLevel { get }         // .safe / .standard / .aggressive
    var reversible: Bool { get }

    func preview(_ ctx: Context) async throws -> PreviewResult   // what WOULD happen (dry-run)
    func apply(_ ctx: Context)   async throws -> ActionOutcome    // execute + write to Journal
    func revert(from: JournalEntry) async throws                 // undo using the backup
}
```

### Declarative action (the bulk of the catalog)

`actions/cleanup.yaml`:

```yaml
- id: clear-user-caches
  title: { en: "Clear user caches", pt: "Limpar caches do usuário" }
  risk: standard
  docs:
    en: "Removes ~/Library/Caches. Apps rebuild these; frees space and can fix freezes."
    pt: "Remove ~/Library/Caches. Apps recriam; libera espaço e pode resolver travamentos."
  strategy:
    type: delete-paths          # automatic backup before deletion
    paths: [ "~/Library/Caches/*" ]
    revert: restore-from-backup  # SafetyKit knows how to restore
```

A `DeclarativeAction` only declares **which strategy** it uses. Each strategy is implemented
**once** in Swift, with correct backup/revert, and reused by many YAML entries.

**Closed set of strategies (target ~6–8):**

- `delete-paths` — back up then delete files/dirs.
- `defaults-write` — change a `defaults` value; back up the **old** value.
- `disable-login-item` — record prior state, disable.
- `unload-launch-agent` — record prior plist/state, unload.
- (more added natively as needed — never as arbitrary shell.)

Because the set of strategies is small and closed, the safety net is auditable and
thoroughly tested. The *actions* (YAML) grow freely without new code.

### Native action (where power is needed)

Complex actions are Swift modules, e.g. uninstalling bloatware with leftover detection:

```swift
struct UninstallAppAction: Action {   // find the .app, kill processes, remove
    // + scan orphaned prefs/caches/launch agents, all backed up in the Journal
}
```

## 5. Safety net (SafetyKit + Journal)

Every action goes through one 4-step flow — nothing executes outside it:

```
1. PREVIEW   → shows exactly what will change (nothing is touched)
2. BACKUP    → copies affected files/values to ~/.macbroom/backups/<run-id>/
3. APPLY     → runs the strategy
4. JOURNAL   → writes an entry: action, timestamp, backup path, how to revert
```

- **Dry-run (`--dry-run`)** runs only step 1 and prints the report. Dry-run is the **default**
  posture for any mutating command; real changes require `--apply` or interactive
  confirmation. The easy path is never the destructive one — this protects the future GUI and
  the non-technical user.
- **Backup per strategy:**

  | Strategy | What is backed up |
  | --- | --- |
  | `delete-paths` | copies files to the backup dir before deleting |
  | `defaults-write` | saves the **old** `defaults` value (to restore) |
  | `disable-login-item` / `unload-launch-agent` | records prior state (enabled/plist) |
  | `uninstall-app` (native) | moves `.app` + leftovers to backup (quarantine), not a hard delete |

- **Undo:** `macbroom undo <run-id>` (or `undo --last`) reads the Journal and reverts each
  entry in reverse order, restoring from backup. The Journal lives on disk
  (`~/.macbroom/journal/`), so **undo works in another session, days later**.
- **Retention:** backups have a configurable TTL (e.g. 30 days); `macbroom clean-backups`
  frees space, warning that undo for those runs then stops working.
- **Irreversible actions:** some things are intrinsically irreversible (emptying trash,
  deleting already-rotated logs). These are marked `reversible: false`, shown with a clear
  warning in the preview, and require extra confirmation. We never *pretend* to have undo when
  we do not.

## 6. Diagnostics (the "x-ray" — native modules)

The differentiator. Runs **without privileges** and **changes nothing** (read-only). Answers
"why is my Mac slow?" and recommends catalog actions.

| Area | Native source | Shows |
| --- | --- | --- |
| Memory | `host_statistics64` / `vm_stat` | Memory pressure, swap used, top consumers |
| CPU | `host_processor_info` / `proc_pidinfo` | Processes burning the most CPU now |
| Disk | `URLResourceValues` / `statfs` | Free space, recoverable (caches, logs, trash) |
| Boot | `SMAppService` / `ServiceManagement` | Login items and launch agents that open at boot |
| Bloatware | scan of `/Applications` + size + leftovers | Large/heavy apps that are removal candidates |

**Output in two forms:**

- **Human** (`macbroom scan`): colored, prioritized report — e.g. "🔴 32GB of recoverable
  caches", "🟡 8 apps opening at boot" — each with the suggested command.
- **Machine** (`macbroom scan --json`): for the future GUI and for scripts.

**Link to actions:** each diagnostic finding points to catalog action IDs. E.g. "12GB in
`~/Library/Caches`" → suggests `clear-user-caches`. The natural flow is **`scan` → review
suggestions → `apply` what you want**. The x-ray drives the action; it is not decorative.

## 7. CLI surface

Designed to be obvious and safe by default (the easy path never destroys anything):

```
macbroom scan                    # x-ray of the Mac (read-only), with suggestions
macbroom scan --json             # machine output (future GUI / scripts)

macbroom list                    # list catalog actions (by category / risk)
macbroom list --risk safe        # filter by risk level
macbroom preview <action|group>  # dry-run: shows what WOULD happen (safe default)

macbroom apply <action|group>    # execute (asks confirmation; automatic backup)
macbroom apply --preset quick    # ready presets: quick / deep / bloatware
macbroom apply --yes             # skip confirmation (advanced scripts)

macbroom undo --last             # undo the last run
macbroom undo <run-id>           # undo a specific run
macbroom history                 # list previous runs (from the Journal)

macbroom clean-backups           # free space from old backups
macbroom --lang pt               # force language (default: system language)
```

**Embedded principles:**

- **Safe by default:** `apply` always confirms and backs up; risk is opt-in (`--yes`,
  `--risk aggressive`).
- **Presets** give the "one command fixes it" experience, anticipating the phase-2 GUI's
  single button. `quick` = safe cleanup only; `deep` = cleanup + startup; `bloatware` =
  uninstall selected apps.
- **Groups/categories** mirror the catalog (apply a whole category or individual items).
- **`--lang`** plus auto-detection of the system language (EN/PT).

## 8. Project structure, testing, distribution

**Layout (Swift Package Manager):**

```
macbroom/
├── Package.swift
├── Sources/
│   ├── MacBroomKit/          # the library (engine) — testable without UI
│   │   ├── Actions/          # Action protocol + strategies + native modules
│   │   ├── Safety/           # SafetyKit + Journal + Backup
│   │   ├── Diagnostics/      # native x-ray
│   │   ├── Catalog/          # YAML loader → Action
│   │   └── i18n/             # EN / PT strings
│   └── macbroom/             # the CLI executable (thin, just calls the Kit)
├── actions/                  # YAML catalog (data, versioned)
│   ├── cleanup.yaml
│   ├── startup.yaml
│   └── bloatware.yaml
├── Tests/
│   └── MacBroomKitTests/
└── docs/
```

**Testing (a pillar, since safety is the center):**

- **Unit tests** for each strategy in a temp-file sandbox — prove `apply` does the expected
  thing and `revert` restores **byte for byte**.
- **Catalog validation:** a test that loads all `actions/*.yaml` and fails if any id repeats, a
  strategy does not exist, or an EN/PT translation is missing (a broken contribution fails CI).
- **Golden tests** for diagnostics: mocked input → expected report.

**Distribution:** binary via a **Homebrew tap** (`brew install macbroom`). **Not** the Mac App
Store — its sandbox would forbid exactly the system access the tool needs. Notarization comes
with the GUI.

## 9. Phasing & scope guard

- **Phase 1 (v1 — this spec):** engine + CLI + the 4 categories + safety net + diagnostics +
  i18n.
- **Phase 2 (later):** SwiftUI GUI for non-technical users, plugging into the same
  `MacBroomKit`.

**v1 scope guard (YAGNI):** start with **a few high-confidence actions per category**
(~5–8 each, well tested) rather than aiming for privacy.sexy's 168. Quality and safety over
quantity; the catalog grows later via the community.

## 10. Explicit non-goals for v1

- No GUI (phase 2).
- No arbitrary shell in the catalog (closed strategies only).
- No Mac App Store build.
- No Windows/Linux (macOS only — that focus is the whole point).
- Not aiming for exhaustive action coverage in v1.
