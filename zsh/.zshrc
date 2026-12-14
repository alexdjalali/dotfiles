# ZSH Configuration - Bootstrap
# All configuration lives in conf.d/ modules sourced below.

### Agent shells — environment only ###
# Claude Code sets CLAUDECODE=1 and snapshots this file into every Bash call.
# An agent needs the PATH and exports, not the prompt theme, plugins, aliases
# (cat→bat, ls→eza, rm -i) or splash screens: those change what standard
# commands print and how they fail, and the agent pays for it on every call.
# So agents get 01-env (PATH, GOPATH, exports), mise through its shims (its
# PATH hook needs an interactive prompt), bash-like globbing (an unmatched
# glob stays literal instead of aborting with "no matches found"), and no
# editor or pager that could wait on a terminal nobody is watching.
if [[ -n $CLAUDECODE ]]; then
  export DOTFILES="${DOTFILES:-${${(%):-%x}:A:h:h}}"
  source "$DOTFILES/zsh/conf.d/01-env.zsh"
  (( $+commands[mise] )) && eval "$(mise activate zsh --shims)"
  export EDITOR=true VISUAL=true GIT_EDITOR=true PAGER=cat GIT_PAGER=cat
  setopt NO_NOMATCH
  return
fi

### Powerlevel10k Instant Prompt — keep this near the top ###
# Skip in Warp (has its own prompt rendering; instant prompt causes visual glitches)
if [[ "$TERM_PROGRAM" != "WarpTerminal" ]] && [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

### Oh My Zsh ###
export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="powerlevel10k/powerlevel10k"

# Disable Oh My Zsh auto-update (must be set before sourcing)
DISABLE_AUTO_UPDATE="true"
DISABLE_UPDATE_PROMPT="true"

# Plugins
# - git: REMOVED — defines ~176 aliases; custom aliases in conf.d/04-aliases.zsh instead
# - fzf: REMOVED — double-inits with conf.d/06-fzf.zsh
# - history-substring-search: REMOVED — atuin handles history (conf.d/09-tools.zsh)
plugins=(
  fzf-tab
  zsh-autosuggestions
  zsh-syntax-highlighting
  docker
  kubectl
  colored-man-pages
)

# Add fpath entries BEFORE sourcing OMZ so compinit picks them up on first pass
# GitHub CLI completions (cached to avoid fork on every shell start)
if (( $+commands[gh] )); then
  if [[ ! -f ~/.zsh_completions/_gh || ~/.zsh_completions/_gh -ot $(whence -p gh) ]]; then
    mkdir -p ~/.zsh_completions
    gh completion -s zsh > ~/.zsh_completions/_gh
  fi
  fpath=(~/.zsh_completions $fpath)
fi

# Additional completions (user-local)
fpath=(~/.zsh/functions $fpath)

source $ZSH/oh-my-zsh.sh

# Dotfiles root (used by conf.d modules): the repo this file lives in, found
# through the ~/.zshrc link, so the repo can be cloned anywhere
export DOTFILES="${DOTFILES:-${${(%):-%x}:A:h:h}}"

# Source all conf.d modules in order
for conf in "$DOTFILES/zsh/conf.d/"*.zsh(N); do
  source "$conf"
done

# Zoxide - smarter cd (MUST be at end of .zshrc)
# Use `z` / `zi` directly — aliasing cd breaks fzf-tab previews and scripts
# _cache_init is defined in conf.d/09-tools.zsh (sourced above) — caches the
# init script so zoxide isn't forked on every shell start.
_cache_init zoxide zoxide init zsh

# Local overrides that must win over conf.d (~/.zshrc.local loads first, from
# conf.d/01-env.zsh, so a tracked alias of the same name beats it).
[[ -f ~/.zshrc.local.post ]] && source ~/.zshrc.local.post
