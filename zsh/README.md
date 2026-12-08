# Zsh

Oh My Zsh + Powerlevel10k, themed Catppuccin Mocha, split into numbered
`conf.d/` modules that `.zshrc` sources in order. `install.sh` (repo root)
installs everything below and links `~/.zshrc` and `~/.p10k.zsh` here.

## Layout

| File | What it sets up |
|---|---|
| `.zshrc` | p10k instant prompt, Oh My Zsh and its plugins, `gh` completions, then every `conf.d/*.zsh`, zoxide, and `~/.zshrc.local.post` |
| `conf.d/01-env.zsh` | `~/.zshrc.local`, locale (`LANG`), `EDITOR`, `PATH`, `PROJECT_ROOTS`, bat/eza colors |
| `conf.d/02-completions.zsh` | completion styles, fzf-tab previews, alias expansion on space |
| `conf.d/03-history.zsh` | history options, autosuggestion and syntax-highlighting colors |
| `conf.d/04-aliases.zsh` | aliases (git, docker, k8s, go, pnpm, nvim, eza/bat replacements) |
| `conf.d/05-functions.zsh` | shell functions (docker, git, k8s, nvim, tmux, search, `proj`, `gca`) |
| `conf.d/06-fzf.zsh` | fzf keybindings and theme, fzf pickers, `helpme` (Alt+H) |
| `conf.d/07-visual.zsh` | `~/.p10k.zsh`, `sep`, `ds`, `.project-name` banners |
| `conf.d/08-iterm.zsh` | iTerm2 only: shell integration, badge vars, tab colors, titles |
| `conf.d/09-tools.zsh` | cached direnv/atuin init (`_cache_init`), mise, fastfetch splash |
| `conf.d/10-aws.zsh` | `aws-export` / `aws-unexport` for Terraform |
| `conf.d/11-logins.zsh` | per-account AWS and Auth0 sign-in helpers |
| `libexec/work-browser/open` | opens URLs in a named Chrome profile (used by the sign-in helpers) |
| `libexec/cruft/cruft` | the `cruft` disk cleaner (see *Common commands*) |
| `.zshrc.local.example` | template for the untracked `~/.zshrc.local` |

## Behaviour worth knowing

- **Alias expansion on space.** Abbreviations expand as you type (`gs` →
  `git status`). Aliases that replace a standard command (`ls`, `cat`, `rm`,
  `vim`, … listed in `GLOBALIAS_FILTER_VALUES`) stay as typed, so history keeps
  what you wrote.
- **History** is atuin's (Ctrl-R); zsh's own history is shared between sessions.
- **`grep` and `find` are not aliased** to `rg`/`fd` (scripts rely on their
  flags); use `rg`/`fd` directly. `cat` is `bat --style=plain` (`ccat` is the
  real one), and `rm`/`mv`/`cp` ask before overwriting.
- **Tool init is cached** under `~/.cache/zsh-init/`, one file per command
  line, refreshed when the tool's binary changes. Delete the folder to force it.
- **iTerm2 tab titles** show the running command's name only, never its
  arguments, which can hold secrets.
- **Durations** come from the p10k `command_execution_time` segment; fastfetch
  runs once per new terminal (not inside tmux).

## Common commands

`helpme` (or Alt+H) lists every alias and function, searchable. A selection:

| Command | Does |
|---|---|
| `gs` `ga` `gc` `gp` `gl` `glog` | git status / add tracked / commit -m / push / pull / graph log |
| `gac "msg"` | stage tracked changes and commit |
| `ghub`, `ghub-pr`, `ghub-issues`, `ghub-actions` | open the repo, its PRs, issues or actions in the browser (`gh`) |
| `v file:42` | open a file at a line in nvim |
| `ve`, `vrg pattern`, `vr` | fzf file picker / ripgrep → nvim / recent files |
| `proj` | pick a project under `PROJECT_ROOTS`, open it in nvim |
| `tn [name]`, `ta` | new tmux session with nvim / attach with a picker |
| `dstop`, `drm`, `dexec name` | stop running containers / prune stopped ones / shell into one |
| `killport 8080` | stop what listens on a port (SIGTERM, SIGKILL after ~2 s) |
| `cruft [--yes] [target…]` | list (dry run) or remove disk cruft: app copies left by killed agent/MCP browsers, browser caches, Docker images, `.terragrunt-cache`, and the uv/npm/pnpm/yarn/Go/cargo/pre-commit/brew caches; groups `agents`, `lang`, `all` |
| `aws-export [profile]` | export a signed-in profile's credentials and `TF_VAR_*` for Terraform |

## Customization

### Project Roots

`proj`, `gca` (git-check-all) and the Raycast project scripts search the
colon-separated `PROJECT_ROOTS` (default in `conf.d/01-env.zsh`). Override it in
`~/.zshrc.local`:
```bash
export PROJECT_ROOTS="$HOME/projects:$HOME/work"
```

### Cloud Sign-In (AWS + Auth0)

`conf.d/11-logins.zsh` has one sign-in command per account. Each AWS sign-in opens in
a named Chrome profile (`zsh/libexec/work-browser/open`), never whichever profile was
last focused: `work` in `WORK_CHROME_PROFILE`, `gt` and `solidbio` in
`PERSONAL_CHROME_PROFILE`. Auth0's `work` login gets its own profile; `auth0-login-gt`
uses the default browser. Each AWS session is cached separately, so every account stays
signed in at once.

`aws login` can't choose the account: it uses the console session already open in that
Chrome profile and rewrites the profile's `login_session` to it. So gt and solidbio
share `PERSONAL_CHROME_PROFILE` safely only with the console's multi-session support
on and both accounts signed in there; pick the matching session on the login page. When
a login lands on another account, the helper puts the profile's old session back and
fails, naming both.

| Command | Signs in to |
|---|---|
| `aws-login-work` | the `WORK_SSO_SESSION` Identity Center session |
| `aws-login-gt` | the `GT_AWS_PROFILE` `aws login` profile, from `PERSONAL_CHROME_PROFILE` |
| `aws-login-solidbio` | the `SOLIDBIO_AWS_PROFILE` `aws login` profile, from `PERSONAL_CHROME_PROFILE` |
| `auth0-login-work` | the Auth0 CLI from the `WORK_AUTH0_CHROME_PROFILE` profile, then makes `WORK_AUTH0_TENANT` the default |
| `auth0-login-gt` | the Auth0 CLI (tenant picked on the login page) |

The names are machine-only, so they go in the untracked `~/.zshrc.local` (never
in this public repo); a helper stops with a message when one is unset:
```bash
export WORK_SSO_SESSION="<sso-session name in ~/.aws/config>"
export WORK_AUTH0_TENANT="<tenant>.auth0.com"
export GT_AWS_PROFILE="<aws login profile name>"
export SOLIDBIO_AWS_PROFILE="<aws login profile name>"
export WORK_CHROME_PROFILE="Profile 1"         # work AWS; chrome://version → Profile Path
export PERSONAL_CHROME_PROFILE="Profile 2"     # gt and solidbio AWS
export WORK_AUTH0_CHROME_PROFILE="Profile 2"   # Auth0
```

### Add Custom Aliases

Put personal and machine-only aliases (anything that depends on files the repo
doesn't track) in `~/.zshrc.local`. It is sourced first, from `conf.d/01-env.zsh`,
so it can add new names and set variables like `PROJECT_ROOTS`, but a tracked
alias with the same name loads later and wins. To override a tracked alias, put
yours in `~/.zshrc.local.post`, which `.zshrc` sources last. Don't give an alias
the name of a tracked function (`conf.d/05-functions.zsh`): zsh refuses to define
the function and stops loading the rest of that file. For example:
```bash
alias myproject='cd ~/projects/myproject && nvim'
```

## Security

Secrets and machine-only names go in `~/.zshrc.local`, which is untracked
(`install.sh` scaffolds it from `.zshrc.local.example`). Never put them in the
tracked modules: this repo is public.

### Terraform credentials

`aws-export [PROFILE]` (default `$AWS_PROFILE`, else `default`) exports the
profile's credentials with `aws configure export-credentials`, plus
`AWS_ACCOUNT_ID`, `TF_VAR_account_id` and `TF_VAR_aws_region`. The profile must
already be signed in; it fails rather than running `aws login`, which would open
the last-focused Chrome profile and could pick the wrong account. `aws-unexport`
clears them.
