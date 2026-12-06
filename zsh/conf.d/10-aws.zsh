# AWS — export a profile's credentials as env vars for Terraform/Terragrunt
# `aws login` + login_session handles CLI auth natively, but Terraform's Go SDK
# can't read login_session, so aws-export hands it raw credentials instead.

# aws-export [PROFILE] exports PROFILE's credentials (default: $AWS_PROFILE, else
# "default") plus AWS_ACCOUNT_ID and the TF_VAR_* Terraform reads. The profile
# must already be signed in: it never runs `aws login` itself, which would open
# whichever Chrome profile was last focused and can sign in to the wrong account
# (use the aws-login-* helpers in 11-logins.zsh).
aws-export() {
  local profile=${1:-${AWS_PROFILE:-default}} account creds
  account=$(aws sts get-caller-identity --profile "$profile" --query Account --output text 2>/dev/null) ||
    { print -u2 "aws-export: $profile is not signed in; run its aws-login-* helper first"; return 1; }
  creds=$(aws configure export-credentials --profile "$profile" --format env) ||
    { print -u2 "aws-export: could not export credentials for $profile"; return 1; }
  eval "$creds"

  export AWS_ACCOUNT_ID="$account"
  export TF_VAR_account_id="$AWS_ACCOUNT_ID"
  export TF_VAR_aws_region="${AWS_REGION:-us-east-1}"

  echo "AWS credentials ready for $profile (account $AWS_ACCOUNT_ID)"
  echo "  TF_VAR_account_id=$TF_VAR_account_id"
  echo "  TF_VAR_aws_region=$TF_VAR_aws_region"
}

# aws-unexport clears everything aws-export set.
aws-unexport() {
  unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_CREDENTIAL_EXPIRATION
  unset AWS_ACCOUNT_ID TF_VAR_account_id TF_VAR_aws_region
  echo "AWS credential env vars cleared."
}
