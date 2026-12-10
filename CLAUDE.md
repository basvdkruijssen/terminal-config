# CLAUDE.md

Guidance for working on this repo (`basvdkruijssen/terminal-config`), not the
global instructions it distributes (those live in `home/dot_claude/CLAUDE.md`).

## What this repo is

Two independent halves, deployed by the same `scripts/setup.sh`/`setup.ps1`,
that happen to share one machine-setup script for convenience:

- **Claude Code/Desktop config**: `.claude-plugin/`, `plugins/`,
  `scripts/package-desktop-skills.*` — a plugin marketplace and skill
  distribution mechanism. The Claude Desktop zips are built from the plugin's
  skills by that script, never maintained as copies. See the root `README.md`
  for what's in each.
- **Dotfiles**: `home/` plus `.chezmoiroot` at the repo root — a
  [chezmoi](https://www.chezmoi.io) source tree deploying a cross-shell
  [Starship](https://starship.rs) prompt (PowerShell 7, bash, zsh) *and* the
  global Claude Code files (`~/.claude/CLAUDE.md`, the status-line script,
  under `home/dot_claude/`), synced to `~` on every machine. One deployment
  mechanism for everything in `~`, and no symlinks anywhere, so the setup
  needs neither elevation nor Windows Developer Mode. The prompt half was
  merged in from a formerly separate, formerly-private `starship` repo.
  `.chezmoiroot` (content: `home`) tells chezmoi to treat `home/` as its
  source root, so everything else in this repo (`README.md`, `scripts/`,
  `plugins/`, ...) is invisible to it and never gets deployed to `~`. Full design rationale and day-to-day chezmoi usage:
  [`docs/starship-prompt.md`](./docs/starship-prompt.md).
- There is no build step. `scripts/check.sh` is the test suite for both
  halves, and CI runs it (see below) — "correctness" means the
  plugin/marketplace JSON is valid, and for the dotfiles half, that the
  TOML/template files are valid and `chezmoi apply` produces the right output
  per OS.

## Validating changes

Run `scripts/check.sh` before pushing (`scripts/check.sh starship chezmoi` for
just some sections; the header of the script lists them). CI runs the same
script in `.github/workflows/validate.yml` with `CHECK_STRICT=1`, so a section
whose tool is missing fails there instead of being skipped. It covers: manifest
JSON, plugin version agreement and `claude plugin validate`; skill names and
dangling skill references; `starship.toml` parsing, empty values and a floor on
the Nerd Font glyph count (the "Critical gotcha" below — lower
`MIN_BMP_GLYPHS`/`MIN_SUPPLEMENTARY_GLYPHS` in the script when you remove an icon
on purpose); a chezmoi init/apply/verify into a scratch directory per OS
(including the self-guarding `.ps1.tmpl`); PowerShell syntax; and that the two
Desktop packagers produce identical output.

The commands below are for debugging a single piece by hand.

```bash
# Render/validate the prompt config directly, without touching the deployed one
STARSHIP_CONFIG="$(pwd)/home/dot_config/starship.toml" starship explain
STARSHIP_CONFIG="$(pwd)/home/dot_config/starship.toml" starship prompt

# Preview what chezmoi would change on this machine without applying it
chezmoi apply --source home -n -v      # or: chezmoi diff

# Render a .tmpl file the way chezmoi would. `--promptString` is keyed on the
# prompt TEXT, not the variable name, and `promptStringOnce` returns an existing
# answer from your real config first, so point --config at an empty scratch file
chezmoi execute-template --init --no-tty --config /tmp/empty.toml \
  --promptString "Machine type (work/personal)=personal" < path/to/file.tmpl

# Shell script syntax check
bash -n home/dot_config/shell/init.sh
bash -n scripts/setup.sh

# PowerShell syntax check (no pwsh execution needed)
pwsh -NoProfile -Command '$null = [System.Management.Automation.PSParser]::Tokenize((Get-Content -Raw "scripts/setup.ps1"), [ref]$null); "OK"'
```

## Critical gotcha: Nerd Font icons can silently go missing

Icons in `starship.toml` are Nerd Font glyphs. Two ranges behave differently
when edited through a text-generation pipeline (Write/Edit tools, or copy-paste
through an LLM):

- **Supplementary Plane glyphs** (Material Design Icons, e.g. `` U+F0000+,
  4-byte UTF-8) survive being typed/edited reliably.
- **BMP Private Use Area glyphs** (U+E000–U+F8FF — most FontAwesome/Devicons/
  Octicons glyphs, e.g. the git-branch icon, Python/​.NET devicons, clock/hourglass
  icons; 3-byte UTF-8) can silently collapse to an **empty string** with no error,
  no warning, and no visual difference in a diff viewer that can't render the glyph
  either.

This has happened for real in this repo (see git history around the "Fix lost
Nerd Font glyphs" commit) — icons for git branch, git state, .NET, Python, time,
cmd_duration, and directory substitutions all silently went blank across two
separate edits.

**After adding or changing any icon**, verify the byte-level content instead of
trusting the visual diff:

```bash
grep -n 'symbol = ""' home/dot_config/starship.toml   # catches obviously-empty ones
sed -n '<line>p' home/dot_config/starship.toml | xxd  # confirm real bytes exist
```

Prefer sourcing new icons from an authoritative output you can copy bytes from
verbatim (`starship preset <name>`, another module's already-correct symbol)
over hand-typing a glyph. If you must construct one from a codepoint, do it with
`perl -CSD` and `\x{XXXX}` escapes rather than pasting the character literally.

## Gotcha: `chezmoi init` won't repoint an already-initialized source dir

`chezmoi init <repo>` only clones `<repo>` into the source directory
(`~/.local/share/chezmoi`) when no git repo is there yet; if one already
exists — e.g. a machine previously set up from the standalone `starship` repo
this was merged from — it silently keeps that old remote and applies from it,
with no error or warning of its own. Verified by simulating both cases with
`HOME` pointed at a scratch directory. `scripts/setup.sh`/`setup.ps1` detect a
source-dir remote that matches neither `terminal-config` nor its old name
`claude-config` and skip the `chezmoi apply` step with a warning instead of
silently deploying stale dotfiles; see the "Migrating" note in
`docs/maintaining.md` for the fix.

## Gotcha: `Get-Content -Raw` on an empty file returns AutomationNull, not `$null`

This silently broke the PowerShell prompt on every fresh machine. `setup.ps1`
creates `$PROFILE` if it's missing, then appends the dotfiles hook only if it
isn't already there. The check was `Get-Content $PROFILE -Raw` piped into
`-notmatch`, and on the empty file `New-Item` had just created:

- `Get-Content -Raw` returns `[AutomationNull]::Value` ("no output"), **not**
  `$null` — though `$null -eq $x` on it is still `$true`, which makes it look
  like `$null` when you probe it.
- `AutomationNull -notmatch <pattern>` takes the *collection filter* path and
  returns an **empty collection** — falsy — where a literal `$null` LHS would
  have returned `$true`.

So the `if` never fired, the script printed `$PROFILE already has the dotfiles
hook, skipping.`, no hook was ever written, and PowerShell kept its default
prompt with no Starship — while `chezmoi apply`, `starship.toml` and the
Starship install were all perfectly fine, which is where the debugging time
goes.

**`[string]` does not fix it**: `[string](Get-Content emptyfile -Raw)` is
`$null`, not `""`, so a following `.Contains()` throws instead. Use one of:

```powershell
# Testing for a line in a file — the direct analogue of `grep -Fq`:
if (-not (Select-String -Path $f -SimpleMatch -Pattern $line -Quiet)) { ... }

# Needing the text itself — ?? gives a real empty string (PS7, and this repo
# already #Requires -Version 7):
$text = ((Get-Content $f -Raw -ErrorAction SilentlyContinue) ?? '').Trim()
```

All three `Get-Content -Raw` reads in `setup.ps1` (`$PROFILE`, `settings.json`,
the Nerd Font version marker) hit this; the latter two would throw under the
script's `$ErrorActionPreference = "Stop"` and abort the whole run. When adding
a new one, verify against a genuinely 0-byte file (`New-Item -ItemType File`) —
`Set-Content -Value ""` writes a newline, so the file is 2 bytes and the bug
does not reproduce:

```powershell
$f = New-Item -ItemType File "$env:TEMP\zero.txt" -Force
(Get-Content $f -Raw) -eq $null            # True — looks like $null
($null -notmatch "x")                      # True   <- what you expect
((Get-Content $f -Raw) -notmatch "x")      # empty  <- what you get
```

## Architecture

- **`.chezmoiroot`** points chezmoi's source root at `home/`, so everything
  else in this repo (`README.md`, `.gitignore`, `scripts/`, `plugins/`,
  `docs/`) is repo-only and never deployed to `~`.
- **`home/dot_claude/`** deploys exactly two entries into `~/.claude`:
  `CLAUDE.md` and `statusline-context.sh`. chezmoi leaves everything else in
  that directory alone (`settings.json`, `plugins/`, `projects/`, ...) because
  it never removes unmanaged files unless a directory is prefixed `exact_` —
  so never rename it to `exact_dot_claude`. `settings.json` is deliberately
  not managed: Claude Code rewrites it at runtime, so `scripts/setup.*` merge
  the `statusLine` key into it instead of replacing the file.
- **`.gitattributes`** pins `*.sh` to LF. chezmoi deploys files verbatim from
  its own clone of this repo, and Windows clones default to
  `core.autocrlf=true`; without the pin, a shell script checked out with CRLF
  would be deployed with CRLF and fail under bash on Linux/macOS/WSL.
- **`home/.chezmoi.toml.tmpl`** runs once at `chezmoi init`, prompting for
  `machineType` (work/personal, stored locally, not in the repo) and — on
  Windows only — configuring chezmoi to run `.ps1` scripts via `pwsh` (PS7)
  instead of Windows PowerShell 5.1.
- **`home/.chezmoiignore`** excludes `dot_config/powershell` on non-Windows and
  `dot_config/shell` on Windows. **Important:** `.chezmoiignore` does NOT apply
  to files under `.chezmoiscripts/` — a script listed there still runs on every
  OS regardless of ignore patterns.
- **OS-conditional scripts**: because ignore doesn't cover scripts, a
  Windows-only script (`home/.chezmoiscripts/run_onchange_install-psmodules.ps1.tmpl`)
  is instead a self-guarding template: its entire body is wrapped in
  `{{- if eq .chezmoi.os "windows" -}} ... {{- end -}}`. On non-Windows it
  renders to an empty string, and chezmoi skips executing a script whose
  rendered content is empty. Without the `{{ if }}` guard, Linux/WSL/macOS hit
  `fork/exec ...: exec format error` trying to run a `.ps1` file with no
  configured interpreter. Follow this same pattern for any future OS-specific
  `run_once_`/`run_onchange_` script.
- **One `starship.toml`, two shell loaders**: `home/dot_config/starship.toml`
  is shared across all platforms. `home/dot_config/powershell/profile.ps1` and
  `home/dot_config/shell/init.sh` are the platform-specific entry points that
  set `STARSHIP_CONFIG`/`$env:STARSHIP_CONFIG` and call `starship init`; they
  also carry the Terraform/Azure aliases and functions (kept in sync between
  the two — `tf`/`tfi`/`tfp`/`tfa`/`tfv`/`tff`, `azwho`/`azsw`, `cc`). Each
  loads an optional machine-local file (`profile.local.ps1` / `init.local.sh`,
  gitignored) for secrets/overrides that shouldn't be in the repo.
- **`starship.toml` structure**: built on Starship's built-in
  `catppuccin-powerline` preset as a base, with project-specific segments
  layered in (Claude Code session/repo indicators, Azure subscription,
  Terraform workspace, .NET/Python versions). All four Catppuccin palettes
  ship in the file; switch flavour by changing the single `palette = ` line.
  Two independent Claude indicators exist — `env_var.CLAUDECODE` (session is
  running inside Claude Code) and `custom.claude` (current directory has a
  `CLAUDE.md`, checked non-recursively — deliberately not `.claude/`, since
  that would also match `~` itself via the global `~/.claude` config dir).
- **`scripts/setup.ps1`/`scripts/setup.sh`** are one-time bootstrap scripts
  covering both halves of this repo: Claude Code plugin install, and (merged
  in from the former `starship` repo) Nerd Font, Starship/chezmoi install,
  `chezmoi init --apply`, shell-profile hookup, and finally the `statusLine`
  merge into `~/.claude/settings.json` — idempotent, safe to re-run, and
  deliberately kept outside `home/` since they're not part of the deployed
  dotfiles. Day-to-day updates don't need them: `chezmoi update` for
  everything in `~`, `claude plugin update` for the plugins.
