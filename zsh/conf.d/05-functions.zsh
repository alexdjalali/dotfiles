# Shell functions (docker, git, k8s, nvim, workflow, utilities)

# Unalias any conflicting aliases before defining functions
unalias dstop drm dprune dexec dlogs gcb gac gbdel kexec kpf v ve vrg vr proj tn ta vf vg 2>/dev/null

# Create directory and cd into it
mkcd() { mkdir -p "$1" && cd "$1"; }

# Docker: Stop all running containers (a failing `docker stop` returns its status)
dstop() {
  local containers=(${(f)"$(docker ps -q)"})
  (( $#containers )) || { echo "No running containers"; return 0; }
  docker stop $containers
}

# Docker: Remove all stopped containers (docker asks to confirm)
drm() { docker container prune; }

# Docker: System prune (with confirmation)
dprune() {
  echo "This will remove all stopped containers, unused networks, dangling images, and build cache"
  read "reply?Continue? (y/N) "
  [[ $reply =~ ^[Yy]$ ]] && docker system prune -af
}

# Docker: Exec into running container (bash if the image has it, else sh)
dexec() { docker exec -it "$1" sh -c 'command -v bash >/dev/null 2>&1 && exec bash || exec sh'; }

# Docker: Follow logs
dlogs() { docker logs -f "$1"; }

# Git: Create and checkout branch
gcb() { git checkout -b "$1"; }

# Git: Stage tracked changes and commit (use `git add` explicitly for new files)
gac() { git add -u && git commit -m "$1"; }

# Git: Delete branch
gbdel() { git branch -d "$1"; }

# Kubernetes: Exec into pod (bash if the image has it, else sh)
kexec() { kubectl exec -it "$1" -- sh -c 'command -v bash >/dev/null 2>&1 && exec bash || exec sh'; }

# Kubernetes: Port forward helper
kpf() { kubectl port-forward "$1" "$2:$2"; }

# Find process using port
port() { lsof -i ":$1"; }

# Stop the processes listening on port $1: SIGTERM first so they can clean up,
# SIGKILL for any still there after ~2s. Returns 1 when nothing holds the port.
killport() {
  local pids=(${(f)"$(lsof -ti ":$1")"}) i
  (( $#pids )) || { echo "No process on port $1"; return 1; }
  kill $pids 2>/dev/null
  for i in {1..10}; do
    pids=(${(f)"$(lsof -ti ":$1")"})
    (( $#pids )) || { echo "Stopped process on port $1"; return 0; }
    sleep 0.2
  done
  kill -9 $pids && echo "Killed process on port $1 (SIGKILL)"
}

# Quick web server
serve() { python3 -m http.server "${1:-8000}"; }

# Extract any archive
extract() {
  if [ -f "$1" ]; then
    case "$1" in
      *.tar.gz|*.tgz) tar -xzf "$1" ;;
      *.tar.bz2|*.tbz2) tar -xjf "$1" ;;
      *.tar.xz) tar -xJf "$1" ;;
      *.tar) tar -xf "$1" ;;
      *.zip) unzip "$1" ;;
      *.rar) unrar x "$1" ;;
      *.7z) 7z x "$1" ;;
      *.gz) gunzip "$1" ;;
      *.bz2) bunzip2 "$1" ;;
      *) echo "Unknown archive format: $1" ;;
    esac
  else
    echo "File not found: $1"
  fi
}

# Quick backup of a file
backup() { cp "$1" "$1.bak.$(date +%Y%m%d-%H%M%S)"; }

# Show PATH in readable format
showpath() { echo $PATH | tr ':' '\n'; }

# --- Neovim Functions ---

# Open file at specific line (e.g., v file.txt:42)
v() {
  if [[ $1 =~ ^(.+):([0-9]+):?([0-9]*)$ ]]; then
    nvim "+${match[2]}" "${match[1]}"
  else
    nvim "$@"
  fi
}

# FZF edit with live preview
ve() {
  local file=$(fzf --preview 'bat --color=always --line-range=:50 {}')
  [[ -n "$file" ]] && nvim "$file"
}

# FZF ripgrep edit (search content then open in nvim)
vrg() {
  local file=$(rg --color=always --line-number --no-heading --smart-case "${*:-}" |
    fzf --ansi \
        --color "hl:-1:underline,hl+:-1:underline:reverse" \
        --delimiter : \
        --preview 'bat --color=always {1} --highlight-line {2}' \
        --preview-window 'up,60%,border-bottom,+{2}+3/3,~3')
  if [[ -n "$file" ]]; then
    nvim "+${file##*:}" "${file%%:*}"
  fi
}

# FZF recent files (nvim oldfiles)
vr() {
  local file=$(nvim --headless -c "echo join(v:oldfiles, '\n')" -c "qa!" 2>&1 | fzf --preview 'bat --color=always {}')
  [[ -n "$file" ]] && nvim "$file"
}

# --- Workflow Functions ---

# Quick project switcher with fzf + nvim
proj() {
  local roots=(${^${(s.:.)PROJECT_ROOTS}}(N/))
  if (( ! $#roots )); then
    echo "proj: no PROJECT_ROOTS directory exists ($PROJECT_ROOTS)" >&2
    return 1
  fi
  local project=$(fd -t d -d 3 . $roots 2>/dev/null | fzf --preview 'eza --tree --level=2 {}')
  if [[ -n "$project" ]]; then
    cd "$project"
    nvim
  fi
}

# Create tmux session with nvim
tn() {
  if [[ -n "$TMUX" ]]; then
    echo "Already inside tmux. Use 'tmux new-session -d -s name' to create a detached session."
    return 1
  fi
  local session_name="${1:-$(basename $PWD)}"
  tmux new-session -s "$session_name" -d
  tmux send-keys -t "$session_name" "nvim" C-m
  tmux attach -t "$session_name"
}

# Attach to existing tmux or create new
ta() {
  if [[ -n "$TMUX" ]]; then
    echo "Already inside tmux. Use 'tmux switch-client -t <session>' to switch sessions."
    return 1
  fi
  if tmux ls 2>/dev/null; then
    tmux attach -t "$(tmux ls | fzf | cut -d: -f1)"
  else
    tn
  fi
}

# Telescope shortcuts (if using Telescope in nvim)
vf() { nvim -c "Telescope find_files"; }
vg() { nvim -c "Telescope live_grep"; }

# Switch to dark mode (system-wide; iTerm profile switch added in 08-iterm.zsh)
dark() {
  osascript -e 'tell app "System Events" to tell appearance preferences to set dark mode to true'
}

# Switch to light mode
light() {
  osascript -e 'tell app "System Events" to tell appearance preferences to set dark mode to false'
}

# Unified search commands (the query is form-encoded: spaces -> +, the rest %XX)
_urlencode() { printf '%s' "$*" | python3 -c 'import sys, urllib.parse; print(urllib.parse.quote_plus(sys.stdin.read()))'; }
search-github() { open "https://github.com/search?q=$(_urlencode "$@")&type=repositories"; }
search-so() { open "https://stackoverflow.com/search?q=$(_urlencode "$@")"; }
search-go() { open "https://pkg.go.dev/search?q=$(_urlencode "$@")"; }
search-pypi() { open "https://pypi.org/search/?q=$(_urlencode "$@")"; }

# Combined dev opener - open project with all tools
dev-open() {
  local project_dir="${1:-.}"
  cd "$project_dir"

  # Start Docker if docker-compose exists
  [ -f "docker-compose.yml" ] && dcup

  # Open in Neovim
  nvim
}

# Quick Note (adds timestamped note to daily file)
qn() {
  local notes_dir="$HOME/notes"
  local today=$(date +%Y-%m-%d)
  local note_file="$notes_dir/$today.md"

  mkdir -p "$notes_dir"

  if [ ! -f "$note_file" ]; then
    echo "# Notes for $today" > "$note_file"
    echo "" >> "$note_file"
  fi

  local timestamp=$(date +%H:%M)
  echo "- [$timestamp] $*" >> "$note_file"
  echo "Note added to $today.md"
}

# Check every repo directly under $PROJECT_ROOTS for uncommitted changes
git-check-all() {
  echo "Checking projects for uncommitted changes..."
  local root dir changes branch
  for root in ${^${(s.:.)PROJECT_ROOTS}}(N/); do
    for dir in "$root"/*/(N); do
      [[ -d "$dir/.git" ]] || continue
      changes=$(git -C "$dir" status --porcelain 2>/dev/null)
      [[ -n "$changes" ]] || continue
      branch=$(git -C "$dir" branch --show-current 2>/dev/null)
      echo "  $(basename "$dir") ($branch) - $(echo "$changes" | wc -l | tr -d ' ') uncommitted changes"
    done
  done
  echo "Done"
}
