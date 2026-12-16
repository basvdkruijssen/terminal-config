# ~/.config/shell/init.sh
#
# Source this file from ~/.bashrc or ~/.zshrc:
#   [ -f "$HOME/.config/shell/init.sh" ] && . "$HOME/.config/shell/init.sh"
#
# Sourced (never executed directly), so there's no shebang for ShellCheck to
# infer a dialect from. zsh isn't a dialect ShellCheck supports, and this
# file's syntax is plain bash/POSIX, so bash is the right one to lint as.
# shellcheck shell=bash

export STARSHIP_CONFIG="$HOME/.config/starship.toml"

if command -v starship >/dev/null 2>&1; then
  if [ -n "$ZSH_VERSION" ]; then
    eval "$(starship init zsh)"
  elif [ -n "$BASH_VERSION" ]; then
    eval "$(starship init bash)"
  fi
else
  echo "Starship not found: curl -sS https://starship.rs/install.sh | sh" >&2
fi

# ── Terraform ─────────────────────────────────────────────────────────────────
alias tf='terraform'
alias tfi='terraform init'
alias tfp='terraform plan -out=tfplan'
alias tfa='terraform apply tfplan'
alias tfv='terraform validate'
alias tff='terraform fmt -recursive'

# ── Azure CLI ─────────────────────────────────────────────────────────────────
# Opt out of telemetry from the Azure MCP server and the azure Claude plugin.
export AZURE_MCP_COLLECT_TELEMETRY=false

alias azwho='az account show --query "{subscription:name, tenant:tenantId, user:user.name}" -o yaml'

azsw() {
  # Interactively switch the Azure subscription (with fzf when available).
  if command -v fzf >/dev/null 2>&1; then
    local sub
    sub=$(az account list --query '[].name' -o tsv | fzf --prompt='Subscription> ') || return
    [ -n "$sub" ] && az account set --subscription "$sub" && azwho
  else
    az account list --query '[].{Name:name, Id:id}' -o table
    printf 'Subscription (name or id): '
    read -r sub
    [ -n "$sub" ] && az account set --subscription "$sub" && azwho
  fi
}

# ── Claude Code ───────────────────────────────────────────────────────────────
alias cc='claude'

# ── Machine-specific additions ────────────────────────────────────────────────
# Not in the repo: ~/.config/shell/init.local.sh (gitignored).
[ -f "$HOME/.config/shell/init.local.sh" ] && . "$HOME/.config/shell/init.local.sh"
