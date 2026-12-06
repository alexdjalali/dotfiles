# Sign-in helpers, one per identity. Each opens its sign-in page in a named Chrome
# profile (zsh/libexec/work-browser/open), never whichever profile was last focused:
# "work" in WORK_CHROME_PROFILE, "gt" and "solidbio" in PERSONAL_CHROME_PROFILE. Each
# AWS session is cached on its own, so every account stays signed in at once.
#
# The names they sign in to are machine-only and live in the untracked
# ~/.zshrc.local, never in this public repo:
#   WORK_SSO_SESSION    the [sso-session] name in ~/.aws/config
#   WORK_AUTH0_TENANT   the Auth0 tenant domain to make the default
#   GT_AWS_PROFILE      the `aws login` profile for the GT account in ~/.aws/config
#   SOLIDBIO_AWS_PROFILE the `aws login` profile for the Solid Bio account
#   WORK_CHROME_PROFILE the Chrome profile directory for work AWS (default "Profile 1")
#   PERSONAL_CHROME_PROFILE the Chrome profile directory for the gt and solidbio logins
#   WORK_AUTH0_CHROME_PROFILE the Chrome profile directory for Auth0

_work_browser_dir="$DOTFILES/zsh/libexec/work-browser"

# _login_need fails with a pointer to ~/.zshrc.local for every unset name.
_login_need() {
  local v rc=0
  for v in "$@"; do
    [[ -n ${(P)v-} ]] || { print -u2 "$v is not set — add it to ~/.zshrc.local"; rc=1; }
  done
  return $rc
}

# aws-login-work signs in to the WORK_SSO_SESSION Identity Center session.
aws-login-work() {
  _login_need WORK_SSO_SESSION || return 1
  BROWSER="$_work_browser_dir/open" aws sso login --sso-session "$WORK_SSO_SESSION" "$@"
}

# _aws_login_in signs in the `aws login` profile named by the variable $1, opening
# the sign-in page in the Chrome profile directory named by the variable $2.
#
# `aws login` takes whichever console session that Chrome profile has open and
# rewrites the profile's login_session to it, so with another account's console open
# it would silently repoint the profile at the wrong account. When the profile already
# names a session and the login picks a different one, the old session is restored
# and the helper fails.
_aws_login_in() {
  local profile_var=$1 chrome_var=$2 profile want got
  shift 2
  _login_need "$profile_var" "$chrome_var" || return 1
  profile=${(P)profile_var}
  want=$(aws configure get login_session --profile "$profile" 2>/dev/null)
  WORK_CHROME_PROFILE="${(P)chrome_var}" BROWSER="$_work_browser_dir/open" \
    aws login --profile "$profile" "$@" || return
  got=$(aws configure get login_session --profile "$profile" 2>/dev/null)
  [[ -z $want || $got == "$want" ]] && return 0
  aws configure set login_session "$want" --profile "$profile"
  print -u2 "aws login signed $profile in as $got, not $want; restored it." \
    "Sign in to $want in that Chrome profile's console (turn on multi-session" \
    "to keep several accounts), pick it on the login page, and rerun."
  return 1
}

# aws-login-gt signs in the GT_AWS_PROFILE session from PERSONAL_CHROME_PROFILE.
aws-login-gt() { _aws_login_in GT_AWS_PROFILE PERSONAL_CHROME_PROFILE "$@"; }

# aws-login-solidbio signs in the SOLIDBIO_AWS_PROFILE session from
# PERSONAL_CHROME_PROFILE.
aws-login-solidbio() { _aws_login_in SOLIDBIO_AWS_PROFILE PERSONAL_CHROME_PROFILE "$@"; }

# auth0-login-work signs the Auth0 CLI in from the WORK_AUTH0_CHROME_PROFILE Chrome
# profile (the Auth0 admin identity, separate from the AWS one) and makes
# WORK_AUTH0_TENANT the default tenant.
auth0-login-work() {
  _login_need WORK_AUTH0_TENANT WORK_AUTH0_CHROME_PROFILE || return 1
  WORK_CHROME_PROFILE="$WORK_AUTH0_CHROME_PROFILE" PATH="$_work_browser_dir:$PATH" auth0 login "$@" &&
    auth0 tenants use "$WORK_AUTH0_TENANT"
}

# auth0-login-gt signs the Auth0 CLI in from the default browser (the tenant is
# picked on the login page).
auth0-login-gt() { auth0 login "$@"; }
