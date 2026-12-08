#!/usr/bin/env bash
# Tests for zsh/libexec/cruft/cruft, the disk-cruft cleaner.
#
# Every test runs the script with HOME=$T and a PATH of only the mocks plus
# /usr/bin:/bin, so the real uv, npm, go, docker or brew are never reached and
# nothing outside $T is deleted.
set -uo pipefail
# shellcheck source=../lib/assert.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

CRUFT="$REPO_ROOT/zsh/libexec/cruft/cruft"

# cruft ARGS...: run the script sandboxed in $T (see the file header).
cruft() {
  HOME="$T" PATH="$MOCK_BIN:/usr/bin:/bin" PROJECT_ROOTS="$T/proj" "$CRUFT" "$@" </dev/null
}

# chrome_clones N: make N fake Chrome code-sign clones under a fake per-user
# temp dir, and mock `getconf DARWIN_USER_TEMP_DIR` to point at it.
chrome_clones() {
  local i
  mock_cmd getconf "$T/var/T/"
  for i in $(seq 1 "$1"); do
    mkdir -p "$T/var/X/com.google.Chrome.code_sign_clone/code_sign_clone.c$i"
    printf 'x' > "$T/var/X/com.google.Chrome.code_sign_clone/code_sign_clone.c$i/f"
  done
}

# Why this test is important:
#   - The default run is a report; deleting caches by accident costs hours of
#     re-downloads, so nothing may go without --yes.
# What it tests:
#   - Without --yes, the Chrome clones and browser caches stay, and the report
#     names each target with a dry-run notice.
test_default_run_deletes_nothing() {
  chrome_clones 2
  mock_cmd lsof
  mkdir -p "$T/.cache/puppeteer"
  local out
  out=$(cruft 2>&1)
  assert_contains "$out" "app-clones" "report lists app-clones"
  assert_contains "$out" "dry run" "dry-run notice"
  assert_eq 2 "$(find "$T/var/X/com.google.Chrome.code_sign_clone" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')" "clones kept"
  [[ -d "$T/.cache/puppeteer" ]] || _fail "puppeteer cache deleted on a dry run"
}

# Why this test is important:
#   - A running Chrome executes from its clone; deleting that one crashes it,
#     while the rest are leftovers of killed instances (agents, MCP).
# What it tests:
#   - With --yes, clones lsof reports open stay; the others are removed.
test_yes_removes_only_orphaned_app_clones() {
  chrome_clones 3
  mock_cmd lsof "Google 1 u txt REG 1,1 1 1 $T/var/X/com.google.Chrome.code_sign_clone/code_sign_clone.c2/f"
  cruft --yes app-clones >/dev/null 2>&1
  assert_eq "code_sign_clone.c2" "$(ls "$T/var/X/com.google.Chrome.code_sign_clone")" "only the open clone is left"
}

# Why this test is important:
#   - Language caches must be cleared through each tool's own command, which
#     knows its layout, locks and read-only files (Go's module cache).
# What it tests:
#   - `cruft --yes lang` calls each installed tool's clean command, and a tool
#     that is not installed is skipped without failing the run.
test_lang_group_uses_each_tools_clean_command() {
  local t
  for t in uv npm go pre-commit; do mock_cmd "$t"; done
  cruft --yes lang >/dev/null 2>&1 || _fail "lang run failed with tools missing"
  assert_contains "$(mock_calls uv)" "cache clean" "uv"
  assert_contains "$(mock_calls npm)" "cache clean --force" "npm"
  assert_contains "$(mock_calls go)" "clean -cache" "go build cache"
  assert_contains "$(mock_calls go)" "clean -modcache" "go module cache"
  assert_eq "clean" "$(mock_calls pre-commit)" "pre-commit"
}

# Why this test is important:
#   - Terragrunt copies every module per unit; the caches grew to 41 GB in one
#     repo and are rebuilt on the next init.
# What it tests:
#   - Every .terragrunt-cache under PROJECT_ROOTS goes; its unit's sources stay.
test_terragrunt_caches_removed_under_project_roots() {
  mkdir -p "$T/proj/infra/live/a/.terragrunt-cache/x" "$T/proj/infra/live/b/.terragrunt-cache"
  printf 'unit' > "$T/proj/infra/live/a/terragrunt.hcl"
  cruft --yes terragrunt >/dev/null 2>&1
  assert_eq "" "$(find "$T/proj" -name .terragrunt-cache)" "caches left"
  [[ -f "$T/proj/infra/live/a/terragrunt.hcl" ]] || _fail "unit source deleted"
}

# Why this test is important:
#   - A typo must not fall through to "clean everything".
# What it tests:
#   - An unknown target exits 2 with usage and runs no clean command.
test_unknown_target_is_rejected() {
  mock_cmd uv
  local out rc
  out=$(cruft --yes nope 2>&1)
  rc=$?
  assert_eq 2 "$rc" "exit code"
  assert_contains "$out" "unknown target: nope" "message"
  assert_eq "" "$(mock_calls uv)" "nothing ran"
}

# Why this test is important:
#   - The script is only useful if the shell finds it by name.
# What it tests:
#   - 04-aliases.zsh defines `cruft` as this checkout's script.
test_cruft_alias_points_at_script() {
  local out
  out=$(HOME="$T" DOTFILES="$REPO_ROOT" zsh -f -c "source $REPO_ROOT/zsh/conf.d/04-aliases.zsh; alias cruft" </dev/null 2>&1)
  assert_contains "$out" "$CRUFT" "alias target"
}

run_test test_cruft_alias_points_at_script
run_test test_default_run_deletes_nothing
run_test test_yes_removes_only_orphaned_app_clones
run_test test_lang_group_uses_each_tools_clean_command
run_test test_terragrunt_caches_removed_under_project_roots
run_test test_unknown_target_is_rejected
finish
