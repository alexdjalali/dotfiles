# External tool initialization (direnv, atuin, mise, fastfetch)

# _cache_init NAME CMD... caches and sources CMD's shell-init output; it is
# regenerated only when NAME's binary is newer than the cache. The cache file is
# named after the whole command, so changing the init flags starts a new cache.
# Avoids forking each tool on every shell startup. Also used by zoxide in .zshrc
# (which is sourced after this file).
_cache_init() {
  local name="$1"; shift
  (( $+commands[$name] )) || return 0
  local cache="${XDG_CACHE_HOME:-$HOME/.cache}/zsh-init/${${(j:_:)@}//[^A-Za-z0-9_-]/_}.zsh"
  if [[ ! -s "$cache" || "$cache" -ot "$commands[$name]" ]]; then
    mkdir -p "${cache:h}"
    "$@" > "$cache" 2>/dev/null
    [[ -s "$cache" ]] || { command rm -f "$cache"; "$@"; return; }
  fi
  source "$cache"
}

# Direnv - load directory-specific env (install: brew install direnv)
_cache_init direnv direnv hook zsh

# Atuin - magical shell history (install: brew install atuin)
_cache_init atuin atuin init zsh --disable-up-arrow

# Mise - universal version manager (install: brew install mise)
# Not cached: `mise activate` bakes the current PATH into its output, so a cached
# copy would pin a stale PATH order until mise itself is upgraded.
(( $+commands[mise] )) && eval "$(mise activate zsh)"

# Fastfetch splash on new terminal (skip inside tmux panes to avoid noise)
if [[ $- == *i* ]] && [[ -z "$TMUX" ]] && [[ -z "$FASTFETCH_SHOWN" ]] && (( $+commands[fastfetch] )); then
  export FASTFETCH_SHOWN=1
  fastfetch --pipe false
fi
