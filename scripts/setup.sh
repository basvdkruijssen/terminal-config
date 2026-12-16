#!/usr/bin/env bash
# One-shot setup for this machine: Claude Code plugins, global CLAUDE.md,
# the context-usage status line, and the Starship prompt/shell dotfiles
# (via chezmoi). Safe to re-run.
#
# Usage:
#   git clone https://github.com/basvdkruijssen/terminal-config.git
#   cd terminal-config
#   ./scripts/setup.sh
#
# Needs no elevation and creates no symlinks: chezmoi deploys real files,
# including ~/.claude/CLAUDE.md and the status-line script, so the script
# behaves the same on locked-down corporate devices and personal ones.
set -euo pipefail

MARKETPLACE_SOURCE="basvdkruijssen/terminal-config"
MARKETPLACE_NAME="bvdk-terminal-config"
DOTFILES_SOURCE="github.com/basvdkruijssen/terminal-config"

TOTAL_STEPS=7
CURRENT_STEP=0

# Prints a "[#####-----] 3/8" bar, then the step title as a banner. Kept as a
# plain ASCII bar (rather than e.g. a spinner) since this script's output is
# also read back from CI logs and piped output, where cursor control codes
# would just show up as garbage.
progress_bar() {
  local step="$1" total="$2" width=30
  local filled=$(( step * width / total ))
  local empty=$(( width - filled ))
  local bar
  bar="$(printf '%*s' "$filled" '' | tr ' ' '#')"
  bar+="$(printf '%*s' "$empty" '' | tr ' ' '-')"
  printf '\n[%s] %d/%d\n' "$bar" "$step" "$total"
}

step() {
  CURRENT_STEP=$((CURRENT_STEP + 1))
  progress_bar "$CURRENT_STEP" "$TOTAL_STEPS"
  echo "== $CURRENT_STEP/$TOTAL_STEPS: $1 =="
}

step "Checking dependencies"
missing_deps=()
for dep in curl git; do
  echo "  checking for $dep..."
  if command -v "$dep" >/dev/null 2>&1; then
    echo "    found: $(command -v "$dep")"
  else
    echo "    not found"
    missing_deps+=("$dep")
  fi
done
if [ "${#missing_deps[@]}" -gt 0 ]; then
  echo "Missing required tool(s): ${missing_deps[*]}" >&2
  echo "Install them first, e.g. on Debian/Ubuntu: sudo apt install ${missing_deps[*]}" >&2
  echo "On Alpine: apk add ${missing_deps[*]}" >&2
  exit 1
fi

step "Checking for the claude CLI"
if command -v claude >/dev/null 2>&1; then
  echo "  found: $(command -v claude) ($(claude --version 2>/dev/null || echo "version unknown"))"
else
  echo "  claude not found on PATH. Installing via the native installer (curl -fsSL https://claude.ai/install.sh | bash)..."
  curl -fsSL https://claude.ai/install.sh | bash
  # The native installer places the launcher in ~/.local/bin, which may not
  # be on PATH yet in this shell (it takes effect for new shells once the
  # installer's rc-file edit is sourced).
  export PATH="$HOME/.local/bin:$PATH"
  if command -v claude >/dev/null 2>&1; then
    echo "  installed: $(command -v claude)"
  else
    echo "claude still not found on PATH after install. Open a new shell and re-run this script, or see https://code.claude.com/docs/en/troubleshoot-install" >&2
    exit 1
  fi
fi

step "Installing Claude Code plugins"
# The marketplace was renamed from bvdk-claude-config. Drop the old registration
# so the plugin isn't installed twice; a fresh install below replaces it.
LEGACY_MARKETPLACE_NAME="bvdk-claude-config"
if claude plugin marketplace list 2>/dev/null | grep -q "$LEGACY_MARKETPLACE_NAME"; then
  echo "  removing legacy marketplace $LEGACY_MARKETPLACE_NAME..."
  claude plugin uninstall "bvdk-pstack-discipline@${LEGACY_MARKETPLACE_NAME}" || true
  claude plugin marketplace remove "$LEGACY_MARKETPLACE_NAME" || true
fi
echo "  adding marketplace $MARKETPLACE_SOURCE..."
claude plugin marketplace add "$MARKETPLACE_SOURCE"
echo "  adding marketplace anthropics/claude-plugins-official (hosts mattpocock-skills)..."
claude plugin marketplace add anthropics/claude-plugins-official
echo "  adding marketplace microsoft/azure-skills (hosts the Azure plugin)..."
claude plugin marketplace add microsoft/azure-skills
echo "  installing bvdk-pstack-discipline@${MARKETPLACE_NAME}..."
claude plugin install "bvdk-pstack-discipline@${MARKETPLACE_NAME}"
echo "  installing mattpocock-skills..."
claude plugin install mattpocock-skills
echo "  installing claude-code-setup and claude-md-management (Anthropic's official helpers)..."
claude plugin install claude-code-setup
claude plugin install claude-md-management
echo "  installing azure@azure-skills (Microsoft's Azure skills and Azure MCP server)..."
claude plugin install azure@azure-skills --scope user
echo "  plugins installed."

step "Nerd Font"
echo "  The Starship prompt below needs a Nerd Font in your terminal emulator for"
echo "  icons to render (otherwise git-branch/clock/folder/etc. show as '?')."
NERD_FONT_NAME="JetBrainsMono Nerd Font Mono"
case "$(uname -s)" in
  Darwin)
    if command -v brew >/dev/null 2>&1; then
      if brew list --cask font-jetbrains-mono-nerd-font >/dev/null 2>&1; then
        echo "  JetBrainsMono Nerd Font already installed, skipping."
      else
        echo "  installing (brew install --cask font-jetbrains-mono-nerd-font)..."
        brew install --cask font-jetbrains-mono-nerd-font
        echo "  font installed."
      fi
    else
      echo "  Homebrew not found; install the font manually from:" >&2
      echo "    https://github.com/ryanoasis/nerd-fonts/releases (JetBrainsMono.zip)" >&2
    fi
    echo "  Installing the font is not enough -- each terminal app picks its own font,"
    echo "  and that's a GUI setting this script can't automate. Set it now:"
    echo "    iTerm2:       Settings (Cmd+,) > Profiles > <profile> > Text > Font"
    echo "    Terminal.app: Settings (Cmd+,) > Profiles > <profile> > Font > Change..."
    echo "    VS Code:      Settings > terminal.integrated.fontFamily"
    echo "    In all cases, pick: \"$NERD_FONT_NAME\", then open a new tab/window."
    ;;
  Linux)
    if grep -qi microsoft /proc/version 2>/dev/null; then
      echo "  Detected WSL: install the font on the Windows side, not in this Linux guest"
      echo "  -- the terminal emulator (e.g. Windows Terminal) picks the font, the WSL"
      echo "  guest has no say in it. Download JetBrainsMono.zip from:"
      echo "    https://github.com/ryanoasis/nerd-fonts/releases"
      echo "  then, on Windows: right-click each .ttf > Install, and set it in the"
      echo "  terminal's GUI: Windows Terminal > Settings > Profiles > <profile> >"
      echo "  Appearance > Font face -> \"$NERD_FONT_NAME\"."
    else
      echo "  Not automated on Linux; install one manually, e.g.:"
      echo "    https://github.com/ryanoasis/nerd-fonts/releases (JetBrainsMono.zip),"
      echo "    unzip into ~/.local/share/fonts, then run: fc-cache -fv"
      echo "  Then set it in your terminal emulator's GUI settings, e.g.:"
      echo "    GNOME Terminal: Preferences > Profile > Text > Custom font"
      echo "    Konsole:        Settings > Edit Current Profile > Appearance > Font"
      echo "    In all cases, pick: \"$NERD_FONT_NAME\", then open a new tab/window."
    fi
    ;;
  *)
    echo "  Unrecognized OS ($(uname -s)); install a Nerd Font manually from:"
    echo "    https://github.com/ryanoasis/nerd-fonts/releases (JetBrainsMono.zip)"
    echo "  and set \"$NERD_FONT_NAME\" as your terminal emulator's font in its GUI settings."
    ;;
esac

step "Installing Starship + chezmoi"
if command -v starship >/dev/null 2>&1; then
  echo "  starship already installed, skipping: $(command -v starship)"
else
  echo "  installing starship (curl -sS https://starship.rs/install.sh | sh)..."
  curl -sS https://starship.rs/install.sh | sh -s -- --yes
  echo "  starship installed."
fi

if command -v chezmoi >/dev/null 2>&1; then
  echo "  chezmoi already installed, skipping: $(command -v chezmoi)"
else
  echo "  installing chezmoi (curl -fsLS get.chezmoi.io | sh)..."
  sh -c "$(curl -fsLS get.chezmoi.io)" -- -b "$HOME/.local/bin"
  echo "  chezmoi installed to $HOME/.local/bin."
fi
export PATH="$HOME/.local/bin:$PATH"

step "Deploying dotfiles (prompt, shell profile, ~/.claude)"
# `chezmoi init <repo>` only clones into the source dir if no git repo is
# there yet; on a machine already set up from the old standalone `starship`
# repo, it silently keeps using that old remote instead of switching to this
# one. Detect that and tell the user how to fix it rather than silently
# applying stale dotfiles.
CHEZMOI_SRC="$HOME/.local/share/chezmoi"
if [ -d "$CHEZMOI_SRC/.git" ]; then
  current_url=$(git -C "$CHEZMOI_SRC" remote get-url origin 2>/dev/null || true)
  case "$current_url" in
    *terminal-config*|*claude-config*|"") ;;
    *)
      echo "  WARNING: chezmoi's source dir ($CHEZMOI_SRC) is still tracking"
      echo "  $current_url, not this repo. 'chezmoi init' will NOT switch it"
      echo "  automatically. If $CHEZMOI_SRC has no changes you care about"
      echo "  (check with: git -C \"$CHEZMOI_SRC\" status), fix it with:"
      echo "    rm -rf \"$CHEZMOI_SRC\" && ./scripts/setup.sh"
      echo "  Skipping the chezmoi apply step for now."
      SKIP_CHEZMOI_APPLY=1
      ;;
  esac
fi
if [ -z "${SKIP_CHEZMOI_APPLY:-}" ]; then
  echo "  running: chezmoi init --apply $DOTFILES_SOURCE"
  chezmoi init --apply "$DOTFILES_SOURCE"
  echo "  dotfiles applied (incl. ~/.claude/CLAUDE.md and ~/.claude/statusline-context.sh)."
fi

init_line='[ -f "$HOME/.config/shell/init.sh" ] && . "$HOME/.config/shell/init.sh"'
link_rc() {
  local rc_file="$1"
  [ -f "$rc_file" ] || touch "$rc_file"
  if ! grep -Fq "$init_line" "$rc_file"; then
    echo "$init_line" >> "$rc_file"
    echo "  added the dotfiles hook to $rc_file"
  else
    echo "  $rc_file already has the dotfiles hook, skipping."
  fi
}
case "$(basename "${SHELL:-bash}")" in
  zsh) link_rc "$HOME/.zshrc" ;;
  *) link_rc "$HOME/.bashrc" ;;
esac

step "Configuring Claude Code (status line, Azure telemetry opt-out)"
# The script itself (~/.claude/statusline-context.sh) was deployed by chezmoi
# in the previous step; this only points Claude Code at it. settings.json is
# deliberately NOT managed by chezmoi: Claude Code rewrites it at runtime, so
# it has to be merged, never replaced.
#
# The same merge sets env.AZURE_MCP_COLLECT_TELEMETRY=false, which switches off
# the telemetry hooks and MCP server telemetry of the azure plugin. Claude Code
# passes `env` to hooks and MCP servers, so it holds in every session however
# Claude is launched, unlike a shell profile export.
mkdir -p "$HOME/.claude"
SETTINGS="$HOME/.claude/settings.json"
[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
STATUSLINE_JSON='{"type":"command","command":"bash ~/.claude/statusline-context.sh"}'

# `command -v python3` can succeed on a broken Windows Store app-execution
# alias that errors when actually run, so verify each candidate executes
# before trusting it.
echo "  looking for jq or python to merge $SETTINGS..."
PY=""
for candidate in python3 python; do
  if command -v "$candidate" >/dev/null 2>&1 && "$candidate" -c "1" >/dev/null 2>&1; then
    PY="$candidate"
    break
  fi
done

if command -v jq >/dev/null 2>&1; then
  tmp=$(mktemp)
  jq --argjson sl "$STATUSLINE_JSON" \
    '.statusLine = $sl | .env = ((.env // {}) + {"AZURE_MCP_COLLECT_TELEMETRY": "false"})' \
    "$SETTINGS" > "$tmp"
  mv "$tmp" "$SETTINGS"
  echo "  merged statusLine and Azure telemetry opt-out into $SETTINGS (via jq)"
elif [ -n "$PY" ]; then
  "$PY" - "$SETTINGS" <<'PYEOF'
import json, sys
path = sys.argv[1]
with open(path) as f:
    data = json.load(f)
data["statusLine"] = {"type": "command", "command": "bash ~/.claude/statusline-context.sh"}
data.setdefault("env", {})["AZURE_MCP_COLLECT_TELEMETRY"] = "false"
with open(path, "w") as f:
    json.dump(data, f, indent=2)
PYEOF
  echo "  merged statusLine and Azure telemetry opt-out into $SETTINGS (via $PY)"
else
  echo "  Neither jq nor a working python found. Add this to $SETTINGS by hand:" >&2
  echo "    \"statusLine\": $STATUSLINE_JSON," >&2
  echo "    \"env\": {\"AZURE_MCP_COLLECT_TELEMETRY\": \"false\"}" >&2
fi

progress_bar "$TOTAL_STEPS" "$TOTAL_STEPS"
echo ""
echo "Done. Restart Claude Code (exit, then run 'claude' again) to load the new plugins."
echo "Then, once per project repo: run /setup-matt-pocock-skills to pick its issue tracker."
echo ""
echo "For the prompt/shell dotfiles: run 'exec \"\$SHELL\" -l' to pick them up in this"
echo "terminal, and see docs/starship-prompt.md for day-to-day chezmoi commands and"
echo "troubleshooting."
echo ""
echo "To update this machine later: 'chezmoi update' refreshes everything deployed to ~"
echo "(prompt, profile, ~/.claude/CLAUDE.md, status line); 'claude plugin update' refreshes"
echo "the plugins. Re-running this script does both and is safe to repeat."
