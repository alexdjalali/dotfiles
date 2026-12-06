#!/usr/bin/env bash
# Tests for install.sh, sourced into a throwaway HOME with every external
# command it runs replaced by a mock, so nothing touches brew, the network or
# the real home directory.
set -uo pipefail
# shellcheck source=../lib/assert.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

# The real git, for reading tracked files after `git` itself is mocked.
REAL_GIT=$(command -v git)

# Mock the external commands install.sh runs, then source it (or a copy at $1)
# with HOME=$T/home.
load_install() {
  local script=${1:-$REPO_ROOT/install.sh} cmd
  for cmd in xcode-select brew curl sudo chsh git nvim uv bat defaults latexmk tee; do
    mock_cmd "$cmd"
  done
  export HOME="$T/home"
  mkdir -p "$HOME"
  # shellcheck source=../../install.sh
  source "$script" </dev/null
}

# Why this test is important:
#   - The tests (and anyone reusing a helper) source install.sh; if sourcing ran
#     the installer it would brew, curl and relink the machine it runs on.
# What it tests:
#   - Sourcing install.sh defines its functions but runs no external command
#     and creates nothing in HOME.
test_sourcing_runs_nothing() {
  load_install
  assert_eq "function" "$(type -t main)" "main after sourcing"
  assert_eq "" "$(cat "$MOCK_DIR"/*.calls 2>/dev/null)" "external commands run while sourcing"
  assert_eq "" "$(ls -A "$HOME")" "files created in HOME while sourcing"
}

# Why this test is important:
#   - install.sh is re-run with --update on every machine; a second run must not
#     pile up backups of links it made itself.
# What it tests:
#   - backup_and_link creates the link, and a second call leaves it alone with
#     no backup directory.
test_backup_and_link_is_idempotent() {
  load_install
  : > "$T/src"
  backup_and_link "$T/src" "$HOME/.cfg" >/dev/null
  backup_and_link "$T/src" "$HOME/.cfg" >/dev/null
  assert_eq "$T/src" "$(readlink "$HOME/.cfg")" "link target"
  [[ -e "$HOME/.dotfiles-backup" ]] && _fail "a backup was made on the second run"
  return 0
}

# Why this test is important:
#   - A fresh machine already has some of these files; linking must not destroy them.
# What it tests:
#   - An existing regular file is moved into the backup directory before the link
#     replaces it.
test_backup_and_link_backs_up_existing_file() {
  load_install
  : > "$T/src"
  echo mine > "$HOME/.cfg"
  backup_and_link "$T/src" "$HOME/.cfg" >/dev/null
  assert_eq "$T/src" "$(readlink "$HOME/.cfg")" "link target"
  assert_eq "mine" "$(cat "$HOME"/.dotfiles-backup/*/.cfg)" "backed-up content"
}

# Why this test is important:
#   - A hardcoded ~/dotfiles links every file to the wrong place when the repo
#     is cloned anywhere else.
# What it tests:
#   - DOTFILES is the directory install.sh itself lives in.
test_dotfiles_dir_derived_from_script_location() {
  mkdir -p "$T/elsewhere"
  cp "$REPO_ROOT/install.sh" "$T/elsewhere/install.sh"
  load_install "$T/elsewhere/install.sh"
  assert_eq "$T/elsewhere" "$DOTFILES" "DOTFILES"
}

# Why this test is important:
#   - The old bootstrap printed "ok" after `|| true`, so a broken plugin install
#     looked like success; and `Lazy! sync` moved every plugin past the lockfile.
# What it tests:
#   - bootstrap_nvim installs the locked versions (`Lazy! restore`) and, when
#     nvim exits non-zero, prints a warning and no "ok".
test_nvim_bootstrap_failure_is_reported() {
  load_install
  mock_cmd nvim "" 1
  local out
  out=$(bootstrap_nvim 2>&1)
  assert_contains "$(mock_calls nvim)" "Lazy! restore" "nvim bootstrap command"
  assert_contains "$out" "[warn]" "bootstrap output"
  assert_not_contains "$out" "[ok]" "bootstrap output"
}

# Why this test is important:
#   - Under `set -e` a missing bat aborted the whole install at the theme step.
# What it tests:
#   - With no bat on PATH, the theme step warns and the script carries on.
test_missing_bat_does_not_abort() {
  load_install
  command rm -f "$MOCK_BIN/bat"
  local out
  out=$(PATH="$MOCK_BIN:/usr/bin:/bin" bash -c 'set -e; source "$1" </dev/null; setup_bat_theme; echo reached' _ "$REPO_ROOT/install.sh" 2>&1)
  assert_contains "$out" "[warn]" "theme step output"
  assert_contains "$out" "reached" "script continued after the theme step"
}

# Why this test is important:
#   - The uv tool list must match what the editor and `just lint` actually use;
#     mypy has no consumer in the nvim config.
# What it tests:
#   - install_uv_tools installs basedpyright and ruff, and not mypy.
test_uv_tools_match_consumers() {
  load_install
  install_uv_tools >/dev/null
  local calls
  calls=$(mock_calls uv)
  assert_contains "$calls" "tool install basedpyright" "uv calls"
  assert_contains "$calls" "tool install ruff" "uv calls"
  assert_not_contains "$calls" "mypy" "uv calls"
}

# Why this test is important:
#   - ~/.gitconfig links to the tracked file, so whatever `git lfs install`
#     writes shows up as a repo diff after every install; `--skip-smudge`
#     rewrote the tracked [filter "lfs"].
# What it tests:
#   - The lfs step runs plain `git lfs install`, and the tracked filter holds
#     exactly the values that command writes.
test_git_lfs_step_matches_tracked_config() {
  load_install
  mock_cmd git-lfs
  setup_git_lfs >/dev/null
  assert_eq "lfs install" "$(mock_calls git)" "git calls"
  local cfg="$REPO_ROOT/git/.gitconfig"
  assert_eq "git-lfs smudge -- %f" "$("$REAL_GIT" config -f "$cfg" filter.lfs.smudge)" "filter.lfs.smudge"
  assert_eq "git-lfs filter-process" "$("$REAL_GIT" config -f "$cfg" filter.lfs.process)" "filter.lfs.process"
}

# Why this test is important:
#   - Link targets can share a basename (~/.a/rules, ~/.b/rules); a flat
#     backup dir made the second move fail and stop the install half done.
# What it tests:
#   - Two existing targets with the same name are both backed up, each under its
#     path relative to HOME, and both get linked.
test_backup_keeps_same_named_targets_apart() {
  load_install
  mkdir -p "$T/src" "$HOME/.a/rules" "$HOME/.b/rules"
  echo a > "$HOME/.a/rules/x"
  echo b > "$HOME/.b/rules/x"
  backup_and_link "$T/src" "$HOME/.a/rules" >/dev/null
  backup_and_link "$T/src" "$HOME/.b/rules" >/dev/null
  assert_eq "a b" "$(cat "$HOME"/.dotfiles-backup/*/.a/rules/x) $(cat "$HOME"/.dotfiles-backup/*/.b/rules/x)" "backed-up contents"
  assert_eq "$T/src $T/src" "$(readlink "$HOME/.a/rules") $(readlink "$HOME/.b/rules")" "link targets"
}

# Writes ~/.dotfiles.local pointing at a checkout in $T/agent, and (with
# "present") an install.sh there that records its argv and exits with $2.
agent_config() {
  printf 'AGENT_CONFIG_REPO=https://example.invalid/agent.git\nAGENT_CONFIG_DIR=%q\n' "$T/agent" > "$HOME/.dotfiles.local"
  [[ ${1-} == present ]] || return 0
  mkdir -p "$T/agent/.git"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> %q\nexit %d\n' "$T/agent.calls" "${2:-0}" > "$T/agent/install.sh"
  chmod +x "$T/agent/install.sh"
}

# Why this test is important:
#   - This repo is public and never names the agent-config repo; a machine
#     without ~/.dotfiles.local must still install everything else.
# What it tests:
#   - With no ~/.dotfiles.local, setup_agent_config warns, clones nothing and
#     returns 0.
test_agent_config_skipped_without_local_settings() {
  load_install
  local out
  out=$(setup_agent_config 2>&1) || _fail "setup_agent_config failed"
  assert_contains "$out" "[warn]" "skip output"
  assert_eq "" "$(mock_calls git)" "git calls"
}

# Why this test is important:
#   - A fresh machine has no agent-config checkout; the installer must fetch it
#     from the URL in ~/.dotfiles.local rather than fail on a missing path.
# What it tests:
#   - A missing checkout is cloned from AGENT_CONFIG_REPO into AGENT_CONFIG_DIR.
test_agent_config_cloned_when_missing() {
  load_install
  agent_config
  setup_agent_config >/dev/null 2>&1
  assert_eq "clone https://example.invalid/agent.git $T/agent" "$(mock_calls git)" "git calls"
}

# Why this test is important:
#   - The iTerm status hooks live here, not in the agent-config repo; without
#     the overlay the rendered ~/.claude/settings.json loses them.
# What it tests:
#   - An existing checkout is not re-cloned, and its install.sh runs with
#     --overlay pointing at this repo's claude/settings.overlay.json.
test_agent_config_installed_with_overlay() {
  load_install
  agent_config present
  setup_agent_config >/dev/null 2>&1
  assert_eq "" "$(mock_calls git)" "git calls"
  assert_eq "--overlay $DOTFILES/claude/settings.overlay.json" "$(cat "$T/agent.calls")" "install.sh args"
}

# Why this test is important:
#   - A failed agent-config install must be visible, but must not stop the
#     shell, tmux and editor steps that follow it.
# What it tests:
#   - When the checkout's install.sh exits non-zero, setup_agent_config warns
#     and returns 0.
test_agent_config_failure_warns() {
  load_install
  agent_config present 1
  local out
  out=$(setup_agent_config 2>&1) || _fail "setup_agent_config failed"
  assert_contains "$out" "[warn]" "failure output"
}

# Why this test is important:
#   - The overlay is merged into ~/.claude/settings.json on every machine; a
#     path under one user's home or a missing event breaks the iTerm status.
# What it tests:
#   - claude/settings.overlay.json is valid JSON whose every hook command is
#     $HOME/.config/iterm2/cc-status, across the nine events iTerm reports.
test_settings_overlay_hooks_use_home() {
  local f="$REPO_ROOT/claude/settings.overlay.json"
  assert_eq "9" "$(jq '.hooks | length' "$f")" "hook events"
  assert_eq "[\"\$HOME/.config/iterm2/cc-status\"]" "$(jq -c '[.hooks[][].hooks[].command] | unique' "$f")" "hook commands"
}

# Why this test is important:
#   - --update skipped `brew bundle`, so Brewfile entries added after a machine
#     was set up never reached it.
# What it tests:
#   - main --update runs the Brewfile step and still skips the one-time
#     bootstrap steps (Xcode CLT, Homebrew, default shell, Oh My Zsh).
test_update_mode_runs_brewfile() {
  load_install
  local f
  for f in install_xcode_clt install_homebrew install_brewfile set_default_shell install_oh_my_zsh \
    link_dotfiles setup_agent_config setup_bat_theme setup_iterm_integration create_directories \
    scaffold_zshrc_local setup_tmux_plugins setup_git_lfs setup_latex bootstrap_nvim install_uv_tools \
    print_next_steps; do
    eval "$f() { echo $f; }"
  done
  local out
  out=$(main --update)
  assert_contains "$out" "install_brewfile" "steps run with --update"
  assert_not_contains "$out" "install_xcode_clt" "steps run with --update"
  assert_not_contains "$out" "install_homebrew" "steps run with --update"
  assert_not_contains "$out" "set_default_shell" "steps run with --update"
  assert_not_contains "$out" "install_oh_my_zsh" "steps run with --update"
}

run_test test_sourcing_runs_nothing
run_test test_backup_and_link_is_idempotent
run_test test_backup_and_link_backs_up_existing_file
run_test test_backup_keeps_same_named_targets_apart
run_test test_dotfiles_dir_derived_from_script_location
run_test test_nvim_bootstrap_failure_is_reported
run_test test_missing_bat_does_not_abort
run_test test_uv_tools_match_consumers
run_test test_git_lfs_step_matches_tracked_config
run_test test_agent_config_skipped_without_local_settings
run_test test_agent_config_cloned_when_missing
run_test test_agent_config_installed_with_overlay
run_test test_agent_config_failure_warns
run_test test_settings_overlay_hooks_use_home
run_test test_update_mode_runs_brewfile
finish
