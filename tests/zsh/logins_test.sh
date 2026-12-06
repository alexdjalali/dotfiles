#!/usr/bin/env bash
# shellcheck disable=SC2016  # zsh code is passed to zsh_with unexpanded on purpose
# Tests for the per-identity sign-in helpers in zsh/conf.d/11-logins.zsh and the
# Chrome-profile launcher in zsh/libexec/work-browser/open.
set -uo pipefail
# shellcheck source=../lib/assert.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
# shellcheck source=../lib/zsh.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/zsh.sh"

WORK_OPEN="$REPO_ROOT/zsh/libexec/work-browser/open"

# env_mock NAME puts a PATH shim for NAME in front of PATH that records, per
# call, its argv, $BROWSER, which `open` the PATH resolves to (the two ways the
# AWS and Auth0 CLIs pick the browser they launch), and the WORK_CHROME_PROFILE
# the launcher would see.
env_mock() {
  cat > "$MOCK_BIN/$1" <<EOF
#!/usr/bin/env bash
printf '%s|BROWSER=%s|open=%s|chrome=%s\n' "\$*" "\${BROWSER-}" "\$(command -v open)" "\${WORK_CHROME_PROFILE-}" >> "$MOCK_DIR/$1.calls"
EOF
  chmod +x "$MOCK_BIN/$1"
}

# Why this test is important:
#   - The work Identity Center sign-in must land in its dedicated Chrome profile,
#     not the default browser's other identity.
# What it tests:
#   - aws-login-work runs `aws sso login` for WORK_SSO_SESSION with BROWSER set to
#     the Chrome launcher.
test_aws_login_work_opens_dedicated_chrome_profile() {
  env_mock aws
  zsh_with 'unset BROWSER WORK_CHROME_PROFILE; WORK_SSO_SESSION=work-sso aws-login-work' 11-logins.zsh >/dev/null 2>&1
  assert_eq "sso login --sso-session work-sso|BROWSER=$WORK_OPEN|open=/usr/bin/open|chrome=" \
    "$(mock_calls aws)" "aws call"
}

# session_mock puts an `aws` shim on PATH that keeps each profile's login_session in
# $MOCK_DIR/sessions/<profile>: `configure get|set login_session` read and write it,
# `login` sets it to $LOGIN_PICKS (the console session the browser "selected") and
# records its argv, BROWSER and WORK_CHROME_PROFILE in aws.calls.
session_mock() {
  mkdir -p "$MOCK_DIR/sessions"
  cat > "$MOCK_BIN/aws" <<SHIM
#!/usr/bin/env bash
store="$MOCK_DIR/sessions"
case "\$1 \$2" in
  "configure get") cat "\$store/\$5" 2>/dev/null ;;
  "configure set") printf '%s' "\$4" > "\$store/\$6" ;;
  *) printf '%s|BROWSER=%s|chrome=%s\n' "\$*" "\${BROWSER-}" "\${WORK_CHROME_PROFILE-}" >> "$MOCK_DIR/aws.calls"
     printf '%s' "\$LOGIN_PICKS" > "\$store/\$3" ;;
esac
SHIM
  chmod +x "$MOCK_BIN/aws"
}

# Why this test is important:
#   - The gt and solidbio sign-ins belong to the personal identity; left to the
#     default browser they open in whichever Chrome profile was last focused, often
#     the work one, and sign in to the wrong account.
# What it tests:
#   - aws-login-gt and aws-login-solidbio run `aws login` for their profile with
#     BROWSER set to the Chrome launcher and PERSONAL_CHROME_PROFILE as the
#     launcher's profile (overriding WORK_CHROME_PROFILE), and succeed when the
#     login keeps the profile's session.
test_aws_login_personal_accounts_open_personal_chrome_profile() {
  session_mock
  printf 'gt-session' > "$MOCK_DIR/sessions/gt-prof"
  local out
  out=$(zsh_with 'unset BROWSER; WORK_CHROME_PROFILE="Profile 5"; PERSONAL_CHROME_PROFILE="Profile 1"
    LOGIN_PICKS=gt-session GT_AWS_PROFILE=gt-prof aws-login-gt; print rc=$?
    LOGIN_PICKS=sb-session SOLIDBIO_AWS_PROFILE=sb-prof aws-login-solidbio; print rc=$?' 11-logins.zsh 2>&1)
  assert_eq "login --profile gt-prof|BROWSER=$WORK_OPEN|chrome=Profile 1
login --profile sb-prof|BROWSER=$WORK_OPEN|chrome=Profile 1" \
    "$(mock_calls aws)" "aws calls"
  assert_not_contains "$out" "rc=1" "exit codes"
}

# Why this test is important:
#   - `aws login` uses whatever console session the browser has open and rewrites
#     the profile to it; with another account's console open, gt's profile would
#     silently point at that account and every later command would hit it.
# What it tests:
#   - When the login picks a session other than the one the profile named, the
#     helper restores the profile's session, names both, and exits non-zero.
test_aws_login_restores_profile_signed_in_to_another_account() {
  session_mock
  printf 'gt-session' > "$MOCK_DIR/sessions/gt-prof"
  local out
  out=$(zsh_with 'PERSONAL_CHROME_PROFILE="Profile 1" LOGIN_PICKS=sb-session GT_AWS_PROFILE=gt-prof aws-login-gt; print rc=$?' 11-logins.zsh 2>&1)
  assert_contains "$out" "signed gt-prof in as sb-session, not gt-session" "message"
  assert_contains "$out" "rc=1" "exit code"
  assert_eq "gt-session" "$(cat "$MOCK_DIR/sessions/gt-prof")" "restored session"
}

# Why this test is important:
#   - The Auth0 CLI opens its device-login page with `open`, so the work sign-in
#     only reaches its Chrome profile — the Auth0 admin's, not the AWS one —
#     through the PATH launcher.
# What it tests:
#   - auth0-login-work runs `auth0 login` with the launcher first on PATH and
#     WORK_AUTH0_CHROME_PROFILE as the launcher's profile (overriding
#     WORK_CHROME_PROFILE), then makes WORK_AUTH0_TENANT the default without it.
test_auth0_login_work_opens_dedicated_chrome_profile() {
  env_mock auth0
  zsh_with 'unset BROWSER WORK_CHROME_PROFILE; WORK_CHROME_PROFILE="Profile 1"; WORK_AUTH0_TENANT=work.example.auth0.com WORK_AUTH0_CHROME_PROFILE="Profile 9" auth0-login-work' 11-logins.zsh >/dev/null 2>&1
  assert_eq "login|BROWSER=|open=$WORK_OPEN|chrome=Profile 9
tenants use work.example.auth0.com|BROWSER=|open=/usr/bin/open|chrome=" \
    "$(mock_calls auth0)" "auth0 calls"
}

# Why this test is important:
#   - gt's Auth0 tenants are signed into from the default browser.
# What it tests:
#   - auth0-login-gt runs `auth0 login` with the system `open` and no override.
test_auth0_login_gt_uses_default_browser() {
  env_mock auth0
  zsh_with 'unset BROWSER WORK_CHROME_PROFILE; auth0-login-gt' 11-logins.zsh >/dev/null 2>&1
  assert_eq "login|BROWSER=|open=/usr/bin/open|chrome=" "$(mock_calls auth0)" "auth0 call"
}

# Why this test is important:
#   - The account/tenant names live only in the untracked ~/.zshrc.local; with
#     one missing, a helper must stop instead of signing in to the wrong place.
# What it tests:
#   - Each name-dependent helper exits non-zero, names every unset variable,
#     and never runs the CLI.
test_logins_refuse_unset_names() {
  env_mock aws
  env_mock auth0
  local err
  err=$(zsh_with 'unset WORK_SSO_SESSION GT_AWS_PROFILE SOLIDBIO_AWS_PROFILE PERSONAL_CHROME_PROFILE WORK_AUTH0_TENANT WORK_AUTH0_CHROME_PROFILE
    aws-login-work; print rc=$?; aws-login-gt; print rc=$?; aws-login-solidbio; print rc=$?; auth0-login-work; print rc=$?' 11-logins.zsh 2>&1)
  assert_contains "$err" "WORK_SSO_SESSION is not set" "aws-login-work"
  assert_contains "$err" "GT_AWS_PROFILE is not set" "aws-login-gt"
  assert_contains "$err" "SOLIDBIO_AWS_PROFILE is not set" "aws-login-solidbio"
  assert_contains "$err" "PERSONAL_CHROME_PROFILE is not set" "personal chrome profile"
  assert_contains "$err" "WORK_AUTH0_TENANT is not set" "auth0-login-work"
  assert_contains "$err" "WORK_AUTH0_CHROME_PROFILE is not set" "auth0-login-work profile"
  assert_not_contains "$err" "rc=0" "exit codes"
  assert_eq "" "$(mock_calls aws)$(mock_calls auth0)" "CLI calls"
}

# Why this test is important:
#   - The launcher is what actually picks the Chrome profile; a wrong flag opens
#     the URL in whichever profile Chrome last used.
# What it tests:
#   - The launcher opens the URL in Google Chrome with --profile-directory set to
#     WORK_CHROME_PROFILE, defaulting to "Profile 1".
test_work_browser_opens_url_in_chrome_profile() {
  mock_cmd sysopen
  env -u WORK_CHROME_PROFILE WORK_OPEN_BIN="$MOCK_BIN/sysopen" "$WORK_OPEN" https://example.com/a </dev/null
  WORK_OPEN_BIN="$MOCK_BIN/sysopen" WORK_CHROME_PROFILE="Profile 2" "$WORK_OPEN" https://example.com/b </dev/null
  assert_eq "-na Google Chrome --args --profile-directory=Profile 1 https://example.com/a
-na Google Chrome --args --profile-directory=Profile 2 https://example.com/b" \
    "$(mock_calls sysopen)" "open calls"
}

run_test test_aws_login_work_opens_dedicated_chrome_profile
run_test test_aws_login_personal_accounts_open_personal_chrome_profile
run_test test_aws_login_restores_profile_signed_in_to_another_account
run_test test_auth0_login_work_opens_dedicated_chrome_profile
run_test test_auth0_login_gt_uses_default_browser
run_test test_logins_refuse_unset_names
run_test test_work_browser_opens_url_in_chrome_profile
finish
