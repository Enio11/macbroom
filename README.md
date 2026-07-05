<!-- Language: English · [Português](README.pt.md) -->

# 🧹 macbroom

> **Declutter and speed up macOS — safely and reversibly.**

![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-black?logo=apple)
![Swift](https://img.shields.io/badge/Swift-6-orange?logo=swift)
![License](https://img.shields.io/badge/license-MIT-blue)
![Status](https://img.shields.io/badge/status-alpha-yellow)

`macbroom` finds what's slowing your Mac down and clears it out — caches, logs,
junk, heavy startup items — with a safety net most cleanup tools don't have:
**every change is previewed, backed up, and undoable.** Nothing is destroyed
without a way back.

It's a native Swift command-line tool driven by a **declarative catalog** of
cleanup actions. Contributors add actions by editing data (YAML), not code.

> **Why another one?** [privacy.sexy](https://github.com/undergroundwires/privacy.sexy)
> nails privacy hardening but has almost no *performance / debloat* content for
> macOS. macbroom borrows the great idea — a data-driven catalog of reversible
> actions — and points it squarely at **slow, cluttered Macs**, built natively
> in Swift and MIT-licensed.

---

## ✨ The safety net (the whole point)

Every action flows through the same four steps — the easy path is never the
destructive one:

```
1. PREVIEW  →  show exactly what would change (nothing is touched)
2. BACKUP   →  copy affected files to ~/.macbroom/backups/<run-id>/
3. APPLY    →  perform the change
4. JOURNAL  →  record it so `undo` works — even days later, in another session
```

- **Dry-run by default.** Mutating commands preview first; real changes need an
  explicit `--yes` or an interactive confirmation.
- **Undo across sessions.** The journal lives on disk, so `macbroom undo` works
  long after the fact.
- **No arbitrary shell.** The catalog can only pick from a fixed, audited set of
  strategies — which is what makes the backup/undo guarantee sound.
- **Honest about the irreversible.** Actions that truly can't be undone are
  marked as such and warn before running.

---

## 🚀 Install

Requires macOS 13+ and a Swift 6 toolchain (Xcode or the Command Line Tools).

```bash
git clone https://github.com/Enio11/macbroom.git
cd macbroom
swift build -c release

# the binary lands here:
.build/release/macbroom --help
```

> Homebrew tap (`brew install macbroom`) is on the roadmap.

---

## 🧑‍💻 Usage

```bash
# See what's in the catalog
macbroom list

# Dry-run: show what an action WOULD do (read-only, changes nothing)
macbroom preview clear-user-caches

# Apply it — asks for confirmation, backs everything up first
macbroom apply clear-user-caches

# Changed your mind? Undo the last run (restores from backup)
macbroom undo --last

# ...or undo a specific run by its id
macbroom undo <run-id>
```

Flags worth knowing:

| Flag | Effect |
| --- | --- |
| `--dry-run` | Preview only; change nothing (safe default posture). |
| `--yes` / `-y` | Skip the confirmation prompt (for scripts). |
| `--lang pt` | Force language (auto-detects your system otherwise). |

### Try it safely in 20 seconds

This runs the full **apply → undo** cycle against a throwaway sandbox — your real
Mac is never touched:

```bash
SANDBOX=/tmp/macbroom-demo
mkdir -p "$SANDBOX/junk" "$SANDBOX/actions"
echo hello > "$SANDBOX/junk/a.txt"
cat > "$SANDBOX/actions/cleanup.yaml" <<'YAML'
- id: clear-demo-junk
  title: { en: "Clear demo junk", pt: "Limpar lixo de teste" }
  risk: standard
  docs: { en: "Deletes demo files.", pt: "Apaga arquivos de teste." }
  strategy:
    type: delete-paths
    paths: [ "/tmp/macbroom-demo/junk/*" ]
YAML

cd "$SANDBOX"
macbroom apply clear-demo-junk --yes   # backs up + deletes
ls junk                                # → empty
macbroom undo --last                   # restores from backup
ls junk                                # → a.txt is back 🎉
```

---

## 🧩 How the catalog works

Actions are **data**, not code. Each is a YAML entry that selects one of a small,
closed set of strategies:

```yaml
- id: clear-user-caches
  title: { en: "Clear user caches", pt: "Limpar caches do usuário" }
  risk: standard          # safe · standard · aggressive
  docs:
    en: "Removes ~/Library/Caches. Apps rebuild these; frees space and can fix freezes."
    pt: "Remove ~/Library/Caches. Os apps recriam; libera espaço e pode resolver travamentos."
  strategy:
    type: delete-paths    # the strategy — implemented once, in Swift, with backup+undo
    paths: [ "~/Library/Caches/*" ]
```

The engine (`MacBroomKit`) implements each *strategy* once — with correct backup
and restore — and hundreds of *actions* can reuse it. Because the strategy set is
small and closed, the safety net is auditable.

All user-facing text is bilingual (`en` / `pt`); macbroom picks the language from
your system, or `--lang`.

**Adding an action** is usually just a few lines of YAML — no Swift required.
See [`CONTRIBUTING`](#-contributing).

---

## 🏗️ Architecture

```
CLI (macbroom)                     ← thin: just wires arguments to the engine
   │
MacBroomKit  (the engine, pure & testable)
   ├── Catalog     — loads YAML → Action
   ├── Action      — preview / apply  (delete-paths today; more coming)
   ├── SafetyKit   — preview · backup · journal · undo
   ├── Journal     — on-disk record of every run (drives cross-session undo)
   └── BackupStore — copies files before they're touched
```

The engine knows nothing about the CLI. A future **SwiftUI app for
non-technical users** (phase 2) will plug into the exact same `MacBroomKit`.

---

## 🗺️ Roadmap

- [x] **Foundation** — engine + safety net + `delete-paths` + CLI (`list` / `preview` / `apply` / `undo`)
- [ ] More strategies — `defaults-write`, disable login items, unload launch agents
- [ ] **Diagnostics** — `macbroom scan`: an x-ray of what's slowing the Mac (CPU / RAM / disk / startup), with suggested actions
- [ ] Bloatware uninstall with leftover detection
- [ ] Homebrew tap
- [ ] Phase 2 — native SwiftUI app on the same engine

---

## 🤝 Contributing

- **New cleanup action?** Add a YAML entry under the catalog with both `en` and
  `pt` text and an existing strategy. The test suite validates every entry.
- **New strategy or engine work?** It lives in `Sources/MacBroomKit/`, always
  behind the backup/undo safety net.
- Run the tests with `swift test`.

Issues and PRs welcome.

---

## 📄 License

[MIT](LICENSE) © Enio Macedo
