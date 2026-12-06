# Completion configuration and fzf-tab
# Note: fpath additions and compinit are handled in .zshrc before OMZ loads

# Completion tweaks (compinit already run by Oh My Zsh)
zstyle ':completion:*' menu select
zstyle ':completion:*' rehash true
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}
zstyle ':completion:*' squeeze-slashes true
zstyle ':completion:*' complete-options true

# Group completions by category with Catppuccin Mocha-styled headers
zstyle ':completion:*' group-name ''
zstyle ':completion:*:descriptions' format $'\e[38;2;137;180;250m-- %d --\e[0m'
zstyle ':completion:*:messages' format $'\e[38;2;249;226;175m-- %d --\e[0m'
zstyle ':completion:*:warnings' format $'\e[38;2;243;139;168m-- no matches --\e[0m'

# Better sorting and caching
zstyle ':completion:*' file-sort modification
zstyle ':completion:*' use-cache on
zstyle ':completion:*' cache-path "$HOME/.zcompcache"

# Process completion
zstyle ':completion:*:*:kill:*:processes' list-colors '=(#b) #([0-9]#)*=34=31'
zstyle ':completion:*:*:kill:*' menu yes select

# fzf-tab configuration
# Disable fzf-tab in Warp — its built-in completion overlay conflicts
if [[ "$TERM_PROGRAM" == "WarpTerminal" ]]; then
  zstyle ':fzf-tab:*' fzf-command ''
else
  zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza --icons --color=always --group-directories-first $realpath 2>/dev/null || ls -la $realpath'
  zstyle ':fzf-tab:complete:ls:*' fzf-preview 'eza --icons --color=always --group-directories-first $realpath 2>/dev/null || ls -la $realpath'
  zstyle ':fzf-tab:complete:cat:*' fzf-preview 'bat --color=always --style=numbers --line-range=:50 $realpath 2>/dev/null || cat $realpath'
  zstyle ':fzf-tab:complete:nvim:*' fzf-preview 'bat --color=always --style=numbers --line-range=:50 $realpath 2>/dev/null || cat $realpath'
  zstyle ':fzf-tab:complete:vim:*' fzf-preview 'bat --color=always --style=numbers --line-range=:50 $realpath 2>/dev/null || cat $realpath'
  zstyle ':fzf-tab:*' fzf-flags --color=bg+:#313244,bg:#1e1e2e,spinner:#f5e0dc,hl:#f38ba8 --color=fg:#cdd6f4,header:#f38ba8,info:#cba6f7,pointer:#f5e0dc --color=marker:#b4befe,fg+:#cdd6f4,prompt:#cba6f7,hl+:#f38ba8 --color=border:#6c7086
  zstyle ':fzf-tab:*' switch-group '<' '>'
fi

# Zoxide fzf-tab preview (same as cd; skipped in Warp along with fzf-tab above)
if [[ "$TERM_PROGRAM" != "WarpTerminal" ]]; then
  zstyle ':fzf-tab:complete:z:*' fzf-preview 'eza --icons --color=always --group-directories-first $realpath 2>/dev/null || ls -la $realpath'
fi

# Alias expansion on space, for abbreviations (gs -> git status). Aliases that
# stand in for a standard command keep the typed name, so the command line and
# history show `cat`, not `bat --style=plain`.
GLOBALIAS_FILTER_VALUES=(ls la ll cat rm mv cp top htop df vi vim vimdiff tree)

# _globalias_expands WORD succeeds when globalias should expand WORD.
_globalias_expands() { (( ! ${GLOBALIAS_FILTER_VALUES[(Ie)$1]} )); }

globalias() {
   if [[ $LBUFFER =~ '[a-zA-Z0-9]+$' ]] && _globalias_expands "$MATCH"; then
       zle _expand_alias
       zle expand-word
   fi
   zle self-insert
}
zle -N globalias
bindkey " " globalias
bindkey "^[[Z" magic-space
bindkey -M isearch " " magic-space
