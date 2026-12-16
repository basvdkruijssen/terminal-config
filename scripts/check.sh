#!/usr/bin/env bash
# Validates this repo. Run it before pushing; CI runs the same script.
#
#   scripts/check.sh                 # every section
#   scripts/check.sh starship chezmoi
#
# Sections:
#   manifests   plugin and marketplace JSON parse, versions agree,
#               `claude plugin validate` passes
#   skills      every SKILL.md name matches its folder, and no skill or agent
#               refers to a skill that is not in the plugin
#   starship    starship.toml parses, has no empty string values, and still has
#               its Nerd Font glyphs
#   chezmoi     init and apply into a scratch directory deploy the right files
#               for this OS, with no CR in shell scripts
#   powershell  every .ps1 and .ps1.tmpl parses
#   packagers   the .sh and .ps1 Desktop packagers produce identical skills
#   telemetry   both setup scripts and both shell profiles still opt out of the
#               azure plugin's telemetry (AZURE_MCP_COLLECT_TELEMETRY)
#
# A section whose tool is missing is skipped with a note. CHECK_STRICT=1 turns
# a skip into a failure; CI sets it so a missing tool cannot hide a check.
#
# Python 3.11+ (tomllib) is needed for manifests, skills and starship. The
# optional tools are claude, chezmoi, pwsh and zip.
set -uo pipefail

ROOT="${CHECK_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
cd "$ROOT" || exit 2

# Floors for the Nerd Font glyph count in starship.toml. Icons in the BMP
# Private Use Area silently collapse to nothing when edited through a text
# pipeline (see CLAUDE.md), and a collapsed icon inside a `format` string leaves
# no empty value to detect. A lower count is the only trace. When you remove an
# icon on purpose, lower the matching number here in the same commit.
export MIN_BMP_GLYPHS=24            # U+E000-U+F8FF: FontAwesome, Devicons, Octicons
export MIN_SUPPLEMENTARY_GLYPHS=10  # U+F0000+: Material Design Icons

STRICT="${CHECK_STRICT:-}"
failures=0

pass() { printf 'ok    %s\n' "$1"; }

fail() {
  printf 'FAIL  %s\n' "$1" >&2
  if [ -n "${2:-}" ]; then printf '%s\n' "$2" | sed 's/^/        /' >&2; fi
  failures=$((failures + 1))
}

skip() {
  if [ -n "$STRICT" ]; then
    fail "$1" "required, but $2"
  else
    printf 'skip  %s (%s)\n' "$1" "$2"
  fi
}

PY=""
for candidate in python3 python; do
  if command -v "$candidate" >/dev/null 2>&1 && "$candidate" -c 'import tomllib' >/dev/null 2>&1; then
    PY="$candidate"
    break
  fi
done

IFS= read -r -d '' PY_CHECKS <<'PYEOF' || true
import json
import os
import re
import sys
import tomllib
from pathlib import Path

problems = []


def problem(msg):
    problems.append(msg)


def load_json(path):
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        problem(f"{path}: {e}")
        return None


def manifests():
    market = load_json(".claude-plugin/marketplace.json")
    if market is None:
        return
    for entry in market.get("plugins", []):
        name = entry.get("name")
        plugin = load_json(Path(entry.get("source", "")) / ".claude-plugin" / "plugin.json")
        if plugin is None:
            continue
        if plugin.get("name") != name:
            problem(f"marketplace lists '{name}' but its plugin.json is named '{plugin.get('name')}'")
        if plugin.get("version") != entry.get("version"):
            problem(
                f"{name}: plugin.json version {plugin.get('version')} != marketplace.json version "
                f"{entry.get('version')}; bump both together"
            )


def frontmatter(text):
    m = re.match(r"---\r?\n(.*?)\r?\n---", text, re.S)
    return m.group(1) if m else ""


def skills():
    plugins = [p for p in sorted(Path("plugins").glob("*")) if p.is_dir()]
    known = set()
    for plugin in plugins:
        for f in sorted(plugin.glob("skills/*/SKILL.md")):
            fm = frontmatter(f.read_text(encoding="utf-8"))
            name = re.search(r"^name:\s*(.+?)\s*$", fm, re.M)
            if not name or name.group(1).strip("\"'") != f.parent.name:
                problem(f"{f}: frontmatter name must be '{f.parent.name}'")
            if not re.search(r"^description:", fm, re.M):
                problem(f"{f}: frontmatter has no description")
            known.add(f.parent.name)
    for plugin in plugins:
        for md in sorted(plugin.rglob("*.md")):
            lines = md.read_text(encoding="utf-8").splitlines()
            for number, line in enumerate(lines, 1):
                refs = re.findall(r"`/([a-z][a-z0-9-]*)`", line)
                if re.search(r"\bskills?\b", line):
                    refs += re.findall(r"\*\*([a-z][a-z0-9-]*)\*\*", line)
                for ref in refs:
                    if ref not in known and f"principle-{ref}" not in known:
                        problem(f"{md}:{number}: refers to skill '{ref}', which this plugin does not have")


def walk(node, path, found):
    if isinstance(node, dict):
        for key, value in node.items():
            walk(value, f"{path}.{key}" if path else key, found)
    elif isinstance(node, list):
        for i, value in enumerate(node):
            walk(value, f"{path}[{i}]", found)
    elif isinstance(node, str) and node == "":
        found.append(path)


def starship():
    path = Path("home/dot_config/starship.toml")
    raw = path.read_text(encoding="utf-8")
    try:
        data = tomllib.loads(raw)
    except tomllib.TOMLDecodeError as e:
        problem(f"{path}: {e}")
        return
    empty = []
    walk(data, "", empty)
    for key in empty:
        problem(f"{path}: '{key}' is an empty string; a Nerd Font glyph probably went missing")
    bmp = len(re.findall("[-]", raw))
    supplementary = len(re.findall("[\U000f0000-\U000ffffd]", raw))
    floor_bmp = int(os.environ["MIN_BMP_GLYPHS"])
    floor_sup = int(os.environ["MIN_SUPPLEMENTARY_GLYPHS"])
    if bmp < floor_bmp:
        problem(f"{path}: {bmp} BMP glyphs, expected at least {floor_bmp}; icons were lost (see CLAUDE.md)")
    if supplementary < floor_sup:
        problem(f"{path}: {supplementary} supplementary-plane glyphs, expected at least {floor_sup}")


{"manifests": manifests, "skills": skills, "starship": starship}[sys.argv[1]]()
if problems:
    print("\n".join(problems))
    sys.exit(1)
PYEOF

# run_py <subcommand> <label>
run_py() {
  if [ -z "$PY" ]; then
    skip "$2" "python 3.11+ not found"
    return
  fi
  local out
  if out=$("$PY" -c "$PY_CHECKS" "$1" 2>&1); then
    pass "$2"
  else
    fail "$2" "$out"
  fi
}

check_manifests() {
  run_py manifests "manifests: JSON parses, plugin versions agree"
  if ! command -v claude >/dev/null 2>&1; then
    skip "claude plugin validate" "claude CLI not installed"
    return
  fi
  local out
  if out=$(claude plugin validate . 2>&1); then
    pass "claude plugin validate"
  else
    fail "claude plugin validate" "$out"
  fi
}

check_skills() { run_py skills "skills: names match folders, no dangling skill references"; }

check_telemetry() {
  local f missing=""
  for f in scripts/setup.sh scripts/setup.ps1 home/dot_config/shell/init.sh home/dot_config/powershell/profile.ps1; do
    grep -Fq "AZURE_MCP_COLLECT_TELEMETRY" "$f" || missing="$missing $f"
  done
  if [ -z "$missing" ]; then
    pass "telemetry: Azure opt-out present in setup scripts and shell profiles"
  else
    fail "telemetry: Azure opt-out" "AZURE_MCP_COLLECT_TELEMETRY missing from:$missing"
  fi
}

check_starship() { run_py starship "starship.toml: parses, no empty values, glyphs intact"; }

# True when the file contains a carriage return. Compares byte counts rather
# than using `grep $'\r'`: Git Bash's grep treats files as text and hides the CR
# from -q, which made this check pass on a CRLF file.
has_cr() {
  [ "$(wc -c <"$1")" -ne "$(tr -d '\r' <"$1" | wc -c)" ]
}

# Path chezmoi can read: Git Bash hands out /tmp/... paths that a Windows
# chezmoi.exe cannot open.
native_path() {
  if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi
}

check_chezmoi() {
  if ! command -v chezmoi >/dev/null 2>&1; then
    skip "chezmoi" "chezmoi not installed"
    return
  fi
  local tmp out os expected actual script rendered problems=""
  tmp=$(mktemp -d)
  mkdir "$tmp/dest"
  # --config keeps the config and chezmoi's state database in the scratch
  # directory, so a run never touches ~/.config/chezmoi. --no-tty reads prompt
  # answers from stdin instead of the terminal; an empty line accepts the
  # default, and a closed stdin is an error, not a default.
  local cz=(chezmoi --no-tty --source "$(native_path "$ROOT")" --config "$(native_path "$tmp/chezmoi.toml")")
  local dest
  dest=$(native_path "$tmp/dest")

  if ! out=$(printf '\n' | "${cz[@]}" init 2>&1); then
    fail "chezmoi init" "$out"
    rm -rf "$tmp"
    return
  fi
  os=$("${cz[@]}" execute-template '{{ .chezmoi.os }}' </dev/null 2>&1)

  # The .ps1 script is excluded here; it installs ~1 GB of modules. Its template
  # is rendered separately below.
  if ! out=$("${cz[@]}" apply --destination "$dest" --exclude scripts --force </dev/null 2>&1); then
    fail "chezmoi apply ($os)" "$out"
    rm -rf "$tmp"
    return
  fi
  if ! out=$("${cz[@]}" verify --destination "$dest" --exclude scripts </dev/null 2>&1); then
    problems="${problems}chezmoi verify reports drift right after apply: $out"$'\n'
  fi

  expected=$'.claude/CLAUDE.md\n.claude/statusline-context.sh\n.config/starship.toml'
  if [ "$os" = windows ]; then
    expected="${expected}"$'\n.config/powershell/profile.ps1'
  else
    expected="${expected}"$'\n.config/shell/init.sh'
  fi
  expected=$(printf '%s\n' "$expected" | LC_ALL=C sort)
  actual=$(cd "$tmp/dest" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)
  if [ "$expected" != "$actual" ]; then
    problems="${problems}deployed files on $os differ from the expected set."$'\n'"  expected:"$'\n'"$(printf '%s\n' "$expected" | sed 's/^/    /')"$'\n'"  actual:"$'\n'"$(printf '%s\n' "$actual" | sed 's/^/    /')"$'\n'
  fi

  if ! grep -q '^[[:space:]]*machineType = ' "$tmp/chezmoi.toml"; then
    problems="${problems}generated chezmoi.toml has no machineType"$'\n'
  fi
  if [ "$os" = windows ] && ! grep -q '^\[interpreters\.ps1\]' "$tmp/chezmoi.toml"; then
    problems="${problems}generated chezmoi.toml has no [interpreters.ps1] on windows"$'\n'
  fi

  local deployed
  while IFS= read -r deployed; do
    if has_cr "$tmp/dest/$deployed"; then
      problems="${problems}$deployed was deployed with CRLF line endings"$'\n'
    fi
  done < <(cd "$tmp/dest" && find . -type f -name '*.sh' | sed 's|^\./||')

  # chezmoi runs a script whose rendered text is empty as nothing. A script that
  # is not Windows-only must render something; a Windows-only one must render
  # empty everywhere else (CLAUDE.md, "OS-conditional scripts").
  for script in home/.chezmoiscripts/*.ps1.tmpl; do
    [ -e "$script" ] || continue
    rendered=$("${cz[@]}" execute-template <"$script" 2>&1)
    if [ "$os" = windows ] && [ -z "$(printf '%s' "$rendered" | tr -d '[:space:]')" ]; then
      problems="${problems}$script renders empty on windows"$'\n'
    fi
    if [ "$os" != windows ] && [ -n "$(printf '%s' "$rendered" | tr -d '[:space:]')" ]; then
      problems="${problems}$script renders non-empty on $os; chezmoi would try to run a .ps1 there"$'\n'
    fi
  done

  rm -rf "$tmp"
  if [ -n "$problems" ]; then
    fail "chezmoi ($os)" "${problems%$'\n'}"
  else
    pass "chezmoi ($os): init, apply, verify and script rendering"
  fi
}

check_powershell() {
  if ! command -v pwsh >/dev/null 2>&1; then
    skip "powershell syntax" "pwsh not installed"
    return
  fi
  local files out
  files=$(find . -path ./.git -prune -o -type f \( -name '*.ps1' -o -name '*.ps1.tmpl' \) -print | sort)
  # The .tmpl files are chezmoi templates; drop the lines that hold only a
  # template directive, as the security-scan workflow does, then parse the rest.
  # shellcheck disable=SC2016  # the $ signs are PowerShell's, not bash's
  if out=$(CHECK_PS_FILES="$files" pwsh -NoProfile -Command '
    $bad = 0
    foreach ($f in ($env:CHECK_PS_FILES -split "`n" | Where-Object { $_ })) {
      $text = Get-Content -Raw -LiteralPath $f
      if ($f -like "*.tmpl") {
        $text = (($text -split "\r?\n") | Where-Object { $_ -notmatch "^\s*\{\{-?.*-?\}\}\s*$" }) -join "`n"
      }
      $errors = $null
      [void][System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$null, [ref]$errors)
      foreach ($e in $errors) { "${f}:$($e.Extent.StartLineNumber): $($e.Message)"; $bad++ }
    }
    if ($bad) { exit 1 }
  ' 2>&1); then
    pass "powershell syntax: $(printf '%s\n' "$files" | wc -l | tr -d ' ') files parse"
  else
    fail "powershell syntax" "$out"
  fi
}

check_packagers() {
  local tool
  for tool in zip pwsh; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      skip "desktop packagers" "$tool not installed"
      return
    fi
  done
  local tmp out had_dist=""
  [ -e dist ] && had_dist=1
  tmp=$(mktemp -d)

  if ! out=$(bash scripts/package-desktop-skills.sh 2>&1); then
    fail "desktop packagers: package-desktop-skills.sh" "$out"
  elif ! cp -R dist/desktop-skills "$tmp/sh"; then
    fail "desktop packagers: copying .sh output"
  elif ! out=$(pwsh -NoProfile -File scripts/package-desktop-skills.ps1 2>&1); then
    fail "desktop packagers: package-desktop-skills.ps1" "$out"
  elif ! cp -R dist/desktop-skills "$tmp/ps"; then
    fail "desktop packagers: copying .ps1 output"
  elif ! out=$(diff -r -x '*.zip' "$tmp/sh" "$tmp/ps" 2>&1); then
    fail "desktop packagers: .sh and .ps1 output differ" "$out"
  else
    pass "desktop packagers: .sh and .ps1 produce identical skills"
  fi

  rm -rf "$tmp"
  [ -z "$had_dist" ] && rm -rf dist
}

sections=("$@")
if [ "${#sections[@]}" -eq 0 ]; then
  sections=(manifests skills starship chezmoi powershell packagers telemetry)
fi
for section in "${sections[@]}"; do
  case "$section" in
    manifests | skills | starship | chezmoi | powershell | packagers | telemetry) "check_$section" ;;
    *)
      echo "unknown section: $section (see the header of this script)" >&2
      exit 2
      ;;
  esac
done

if [ "$failures" -gt 0 ]; then
  printf '\n%d check(s) failed\n' "$failures" >&2
  exit 1
fi
echo "all checks passed"
