# Environment, PATH, locale, exports

# Source local/private config (for API keys, tokens, etc.)
[[ -f ~/.zshrc.local ]] && source ~/.zshrc.local

# Locale (LANG sets every category; LC_ALL would override per-category choices)
export LANG=en_US.UTF-8

# Editor
export EDITOR="nvim"

# GPG — tell gpg-agent which TTY to use for passphrase prompts
export GPG_TTY=${TTY:-$(tty)}

# Go
export GOPATH="$HOME/go"

# PATHs (consolidated, zsh array form, deduplicated)
# Highest priority first — go-installed tools (project-pinned versions) shadow
# Homebrew's, then Homebrew (Apple Silicon) before Intel path
path=(
  $GOPATH/bin
  /opt/homebrew/bin
  /usr/local/bin
  $HOME/bin
  $HOME/.local/bin
  $HOME/.local/scripts
  $HOME/.cargo/bin(N)
  /opt/homebrew/opt/rustup/bin(N)
  $HOME/.bun/bin(N)
  $HOME/Library/Python/3.*/bin(N)
  $HOME/TechAI/*/bin(N)
  $HOME/Personal/*/bin(N)
  $path
)
typeset -U path  # deduplicate

# Project roots searched by proj, git-check-all and the Raycast project scripts
# (colon-separated; missing directories are skipped). Override in ~/.zshrc.local
# (sourced above). The Raycast scripts source this file to get the same value.
export PROJECT_ROOTS="${PROJECT_ROOTS:-$HOME/projects:$HOME/work:$HOME/dev:$HOME/TechAI:$HOME/Personal}"

# Man pages (user-local)
export MANPATH="$HOME/.local/share/man:$MANPATH"

# Catppuccin Mocha theme for bat
export BAT_THEME="Catppuccin Mocha"

# Catppuccin Mocha-inspired colors for eza/ls
export EZA_COLORS="\
uu=38;5;137:\
gu=38;5;109:\
sn=38;5;150:\
sb=38;5;150:\
da=38;5;110:\
ur=38;5;110:\
uw=38;5;204:\
ux=38;5;150:\
ue=38;5;150:\
gr=38;5;110:\
gw=38;5;204:\
gx=38;5;150:\
tr=38;5;110:\
tw=38;5;204:\
tx=38;5;150:"
