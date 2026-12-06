#!/usr/bin/env bash
# shellcheck disable=SC2016  # zsh code is passed to zsh_with unexpanded on purpose
# Tests for the zsh helper functions in zsh/conf.d/*.zsh.
set -uo pipefail
# shellcheck source=../lib/assert.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
# shellcheck source=../lib/zsh.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/zsh.sh"

# Why this test is important:
#   - `gca` crashed on the first repo it inspected (zsh's $status is read-only),
#     so the uncommitted-work check silently never worked.
# What it tests:
#   - git-check-all lists every dirty repo under all PROJECT_ROOTS, skips clean
#     ones and missing roots, and writes nothing to stderr.
test_git_check_all_reports_dirty_repos() {
  local out err
  make_repo "$T/r1/alpha" dirty
  make_repo "$T/r1/clean"
  make_repo "$T/r2/beta" dirty
  out=$(PROJECT_ROOTS="$T/r1:$T/missing:$T/r2" zsh_with 'git-check-all' 01-env.zsh 05-functions.zsh 2>"$T/err")
  err=$(cat "$T/err")
  assert_contains "$out" "alpha (main) - 1 uncommitted changes" "git-check-all output"
  assert_contains "$out" "beta (main) - 1 uncommitted changes" "git-check-all output"
  assert_not_contains "$out" "clean" "git-check-all output"
  assert_eq "" "$err" "git-check-all stderr"
}

# Why this test is important:
#   - The project switcher must search the same roots as everything else.
# What it tests:
#   - proj passes every existing PROJECT_ROOTS directory (and no missing one) to fd.
test_proj_searches_project_roots() {
  mkdir -p "$T/r1" "$T/r2"
  mock_cmd fd
  mock_cmd fzf
  PROJECT_ROOTS="$T/r1:$T/missing:$T/r2" zsh_with 'proj' 01-env.zsh 05-functions.zsh >/dev/null 2>&1
  local calls
  calls=$(mock_calls fd)
  assert_contains "$calls" "$T/r1" "fd search paths"
  assert_contains "$calls" "$T/r2" "fd search paths"
  assert_not_contains "$calls" "$T/missing" "fd search paths"
}

# Why this test is important:
#   - With no root present, fd searched the current directory and proj offered
#     unrelated folders instead of saying what was wrong.
# What it tests:
#   - proj reports the missing roots, returns 1, and never calls fd.
test_proj_reports_missing_roots() {
  mock_cmd fd
  mock_cmd fzf
  local out rc
  out=$(PROJECT_ROOTS="$T/missing" zsh_with 'proj' 01-env.zsh 05-functions.zsh 2>&1)
  rc=$?
  assert_eq 1 "$rc" "proj exit status"
  assert_contains "$out" "no PROJECT_ROOTS directory exists" "proj message"
  assert_eq "" "$(mock_calls fd)" "fd calls"
}

# Why this test is important:
#   - nvim-restore ran `rm -rf` over the git-tracked nvim config; vs/vl/vw saved
#     empty sessions; _make_targets replaced zsh's better built-in completion.
# What it tests:
#   - None of these helpers is defined after loading the completion and
#     function modules.
test_removed_helpers_absent() {
  local out
  out=$(zsh_with 'for f in nvim-backup nvim-restore vs vl vw _make_targets; do whence -w $f; done' \
    compinit 02-completions.zsh 05-functions.zsh 2>/dev/null)
  local f
  for f in nvim-backup nvim-restore vs vl vw _make_targets; do
    assert_contains "$out" "$f: none" "whence -w output"
  done
}

# Why this test is important:
#   - With `exec bash || exec sh` as two commands, leaving a bash session with a
#     non-zero status silently opened a second shell.
# What it tests:
#   - dexec runs exactly one `docker exec`, which picks bash or sh inside the
#     container, even when the session exits non-zero.
test_dexec_runs_one_exec() {
  mock_cmd docker "" 1
  zsh_with 'dexec web' 05-functions.zsh >/dev/null 2>&1
  local calls
  calls=$(mock_calls docker)
  assert_eq 1 "$(grep -c . <<<"$calls")" "number of docker calls"
  assert_contains "$calls" "exec -it web sh -c" "docker call"
}

# Why this test is important:
#   - Same double-shell bug as dexec, for pods.
# What it tests:
#   - kexec runs exactly one `kubectl exec`, which picks bash or sh in the pod.
test_kexec_runs_one_exec() {
  mock_cmd kubectl "" 1
  zsh_with 'kexec api-0' 05-functions.zsh >/dev/null 2>&1
  local calls
  calls=$(mock_calls kubectl)
  assert_eq 1 "$(grep -c . <<<"$calls")" "number of kubectl calls"
  assert_contains "$calls" "exec -it api-0 -- sh -c" "kubectl call"
}

# Why this test is important:
#   - helpme is the searchable index of every alias and function; entries it
#     misses are effectively undiscoverable.
# What it tests:
#   - The list handed to fzf includes functions declared with the `function`
#     keyword (rainbow_sep in 07-visual.zsh), aliases defined inside an
#     if-block (the eza `ls` alias in 04-aliases.zsh), and the machine-only
#     aliases in ~/.zshrc.local.
test_helpme_lists_function_keyword_and_indented_aliases() {
  mock_cmd fzf
  printf "alias localonly='echo hi'\n" > "$T/.zshrc.local"
  zsh_with 'helpme' 06-fzf.zsh >/dev/null 2>&1
  local listed
  listed=$(cat "$MOCK_DIR/fzf.stdin")
  grep -qE '^rainbow_sep +\(function\)' <<<"$listed" || _fail "helpme entries: no rainbow_sep function in [$listed]"
  grep -qE '^ls +.*eza --icons' <<<"$listed" || _fail "helpme entries: no eza-backed 'ls' alias in [$listed]"
  grep -qE '^localonly +.*echo hi' <<<"$listed" || _fail "helpme entries: no ~/.zshrc.local alias in [$listed]"
}

# Why this test is important:
#   - The search helpers only turned spaces into +, so an apostrophe, & or #
#     produced a broken or truncated search (same bug as the Raycast scripts).
# What it tests:
#   - search-github, search-so, search-go and search-pypi open URLs with the
#     query form-encoded.
test_search_functions_encode_query() {
  mock_cmd open
  zsh_with 'search-github "don'"'"'t panic"; search-so "a&b"; search-go "x#y"; search-pypi "c++"' 05-functions.zsh
  assert_eq "https://github.com/search?q=don%27t+panic&type=repositories
https://stackoverflow.com/search?q=a%26b
https://pkg.go.dev/search?q=x%23y
https://pypi.org/search/?q=c%2B%2B" "$(mock_calls open)" "URLs opened"
}

# Why this test is important:
#   - The init cache was refreshed only when the tool's binary changed, so
#     editing the init flags (atuin's --disable-up-arrow) kept loading the old
#     script until the next upgrade.
# What it tests:
#   - _cache_init with different arguments for the same tool sources the output
#     of the new arguments, not the cached old one.
test_cache_init_keys_cache_by_args() {
  printf '#!/usr/bin/env bash\necho "print -r -- args:$*"\n' > "$MOCK_BIN/tool"
  chmod +x "$MOCK_BIN/tool"
  local out
  out=$(zsh_with '_cache_init tool tool init --one; _cache_init tool tool init --two' 09-tools.zsh 2>&1)
  assert_eq "args:init --one
args:init --two" "$out" "sourced init output"
}

# Why this test is important:
#   - drm listed every container (`docker ps -aq`), so it tried to remove the
#     running ones too, and its `|| echo` then claimed there was nothing to remove.
# What it tests:
#   - drm runs `docker container prune` (stopped containers only) and nothing else.
test_drm_prunes_only_stopped() {
  mock_cmd docker
  zsh_with 'drm' 05-functions.zsh >/dev/null 2>&1
  assert_eq "container prune" "$(mock_calls docker)" "docker calls"
}

# Why this test is important:
#   - dstop's `&& … || echo` printed "No running containers" when `docker stop`
#     failed, hiding the error.
# What it tests:
#   - With a running container and a failing `docker stop`, dstop returns
#     non-zero and doesn't claim there were no containers.
test_dstop_reports_stop_failure() {
  mock_cmd docker "abc123" 1
  local out rc
  out=$(zsh_with 'dstop' 05-functions.zsh 2>&1)
  rc=$?
  assert_eq 1 "$rc" "dstop exit status"
  assert_not_contains "$out" "No running containers" "dstop output"
}

# Why this test is important:
#   - killport sent SIGKILL straight away, so servers never ran their shutdown
#     (flushing, removing sockets and pid files).
# What it tests:
#   - A process that exits on SIGTERM is stopped without the SIGKILL fallback,
#     and an unused port reports so and returns 1.
test_killport_terms_first() {
  sleep 30 &
  local pid=$! out rc
  # lsof mock: the pid while it's alive, nothing once it's gone.
  printf '#!/usr/bin/env bash\nkill -0 %d 2>/dev/null && echo %d\nexit 0\n' "$pid" "$pid" > "$MOCK_BIN/lsof"
  chmod +x "$MOCK_BIN/lsof"
  out=$(zsh_with 'killport 8080' 05-functions.zsh 2>&1)
  assert_contains "$out" "Stopped process on port 8080" "killport output"
  kill -0 "$pid" 2>/dev/null && _fail "process $pid still running"
  printf '#!/usr/bin/env bash\nexit 1\n' > "$MOCK_BIN/lsof"
  out=$(zsh_with 'killport 8080' 05-functions.zsh 2>&1)
  rc=$?
  assert_eq 1 "$rc" "killport exit status on a free port"
  assert_contains "$out" "No process on port 8080" "killport output on a free port"
}

# aws mock for aws-export: records argv; sts prints an account id unless
# AWS_MOCK_SIGNED_OUT is set; export-credentials prints env exports.
_mock_aws() {
  cat > "$MOCK_BIN/aws" <<MOCK
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$MOCK_DIR/aws.calls"
case "\$1 \$2" in
  "sts get-caller-identity") [[ -n "\${AWS_MOCK_SIGNED_OUT-}" ]] && exit 255; echo 111122223333 ;;
  "configure export-credentials") echo "export AWS_ACCESS_KEY_ID=AKIDTEST"; echo "export AWS_SESSION_TOKEN=tok" ;;
  *) exit 2 ;;
esac
MOCK
  chmod +x "$MOCK_BIN/aws"
}

# Why this test is important:
#   - aws-export read the newest file in ~/.aws/login/cache, whichever account
#     signed in last, so with several accounts signed in Terraform could get
#     another account's credentials.
# What it tests:
#   - aws-export PROFILE asks the CLI for that profile's credentials and account
#     and exports them with the TF_VAR_* values.
test_aws_export_uses_named_profile() {
  _mock_aws
  local out calls
  out=$(zsh_with 'aws-export gt >/dev/null && print -l $AWS_ACCESS_KEY_ID $AWS_SESSION_TOKEN $AWS_ACCOUNT_ID $TF_VAR_account_id' 10-aws.zsh 2>&1)
  assert_eq "AKIDTEST
tok
111122223333
111122223333" "$out" "exported values"
  calls=$(mock_calls aws)
  assert_contains "$calls" "sts get-caller-identity --profile gt" "aws calls"
  assert_contains "$calls" "configure export-credentials --profile gt --format env" "aws calls"
}

# Why this test is important:
#   - Running `aws login` from aws-export opened whichever Chrome profile was
#     last focused, which can sign the profile in to the wrong account.
# What it tests:
#   - With the profile signed out, aws-export fails with a pointer to the
#     aws-login-* helpers, never runs `aws login`, and exports nothing.
test_aws_export_signed_out_never_logs_in() {
  _mock_aws
  local out rc
  out=$(AWS_MOCK_SIGNED_OUT=1 zsh_with 'aws-export gt; rc=$?; print -r -- "key=${AWS_ACCESS_KEY_ID-}"; exit $rc' 10-aws.zsh 2>&1)
  rc=$?
  assert_eq 1 "$rc" "aws-export exit status"
  assert_contains "$out" "aws-login-*" "aws-export message"
  assert_contains "$out" "key=" "exported key"
  assert_not_contains "$out" "key=AKID" "exported key"
  assert_not_contains "$(mock_calls aws)" "login" "aws calls"
}

run_test test_git_check_all_reports_dirty_repos
run_test test_proj_searches_project_roots
run_test test_proj_reports_missing_roots
run_test test_removed_helpers_absent
run_test test_dexec_runs_one_exec
run_test test_kexec_runs_one_exec
run_test test_helpme_lists_function_keyword_and_indented_aliases
run_test test_search_functions_encode_query
run_test test_cache_init_keys_cache_by_args
run_test test_drm_prunes_only_stopped
run_test test_dstop_reports_stop_failure
run_test test_killport_terms_first
run_test test_aws_export_uses_named_profile
run_test test_aws_export_signed_out_never_logs_in
finish
