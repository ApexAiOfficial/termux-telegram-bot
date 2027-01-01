#!/usr/bin/env bash
# Telegram Bot Termux Kit bootstrap.
# Single-bot, polling-first, service-gated deployment.
# Note: this script runs under bash, while generated runit scripts use
# Termux's absolute POSIX sh path because runit executes those files directly.

set -Eeuo pipefail
IFS=$'\n\t'
umask 077

PROGRAM_NAME="$(basename "$0")"

BOT_PATH="${BOT_PATH:-${HOME:-}/telegram-bot}"
BOT_NAME="${BOT_NAME:-telegram-bot}"
HTTP_TIMEOUT="${HTTP_TIMEOUT:-8}"
MINIMAL=0
DRY_RUN=0
REPLACE_EDITED=0
ALLOW_TOKEN_IN_LOG=0
PYTHON_BIN=""

TERMUX_HOME="${HOME:-}"
TERMUX_PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
KIT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
TEMPLATE_DIR="${KIT_DIR}/templates/python-telegram-bot"
KIT_VERSION="$(cat "${KIT_DIR}/VERSION" 2>/dev/null || printf 'unknown')"

# sha256 of every bot.py, requirements.txt and README.md this kit has shipped.
# A deployed file that matches one of these was never edited, so it is safe to
# replace with the current template. Add the old hashes here when a template
# file changes in a release.
SHIPPED_TEMPLATE_HASHES=(
  "bot.py:c08f04920fed3c8db7572afb2d09d2cc43e1be0da6d8625ada39fc87cb6713ff"
  "bot.py:382b4c986c17961a9f01479e6916f39961c764306574232c9ecc10df73eabd24"
  "requirements.txt:190e7af470c18d9f7ea55eb194b19bafdc9605b725eaad05dbbdee9226947527"
  "README.md:bc48af8c651f17c78156ddbaeb60645029cdd8e8a87caa278c813a2fba2bed5b"
)

STATE_DIR="${TERMUX_HOME}/.termux-kit"
STATE_FILE="${STATE_DIR}/telegram-bot-termux-state.json"
BOOTSTRAP_LOG_DIR="${TERMUX_HOME}/bootstrap-logs"
BOOTSTRAP_LOG_FILE=""
BACKUP_ROOT=""
SERVICE_ROOT="${TERMUX_PREFIX}/var/service"
SERVICE_NAME=""
SERVICE_DIR=""
SERVICE_LOG_DIR=""

REQUIREMENTS_STATUS="not_started"
TEMPLATE_STATUS="not_started"
API_STATUS="not_started"
SERVICE_STATUS="not_registered"
PYTHON_VERSION="unknown"

declare -a WARNINGS=()
declare -a ROLLBACK_PAIRS=()
declare -a CLEANUP_FILES=()

usage() {
  cat <<USAGE
Telegram Bot Termux Kit Bootstrap

Usage:
  ./${PROGRAM_NAME} [options]

Options:
  --bot-path PATH   Deployed bot directory. Default: ~/telegram-bot or BOT_PATH.
  --bot-name NAME   Logical bot/service name. Default: telegram-bot or BOT_NAME.
  --minimal         Same as the default today: only what the bot needs is installed,
                    with or without this option.
  --replace-edited  Replace bot.py, requirements.txt and README.md even if you edited
                    them. Without this flag your edited copies are kept. A backup of
                    each replaced file goes to BOT_PATH/.telegram-kit-backups first.
  --allow-token-in-log
                    Go on although the check below says that your own bot.py may write
                    the bot token to the service log. Use it only if you know it doesn't.
  --dry-run         Validate and print the plan. Writes no files, installs no packages,
                    creates no venv, performs no Telegram API call, and creates no service.
  --help            Show this help text.

Before the first run:
  pkg install git python nano   (this script needs Python before it can start)

Environment variables:
  BOT_PATH          Deployed bot directory when --bot-path is not used.
  BOT_NAME          Bot/service name when --bot-name is not used.
  HTTP_TIMEOUT      curl timeout in seconds for Telegram API checks. Default: 8.

Token handling rules:
  - This bootstrap does not create .env automatically.
  - Create BOT_PATH/.env yourself from .env.example after template deployment.
  - BOT_TOKEN must live in .env, not in bot.py, shell history, logs, or command args.
  - BOT_TOKEN is never accepted as a command-line argument.
  - BOT_TOKEN is not written to state JSON.
  - Token-handling code disables shell xtrace before reading .env.
  - .env is read by the shell, so treat it like a script: keep only KEY=value
    lines you wrote yourself.

API and service gate:
  Service registration occurs only after packages, template deployment, venv creation,
  requirement installation, operator-created .env validation, and Telegram getMe success.
  Missing .env is a normal pre-configuration state; no crash-loop service is created.

Log check:
  At INFO level, the httpx library logs every request URL, and those URLs contain
  the bot token. This script reads bot.py, and its own modules that it imports,
  before it registers the service. If they turn on INFO logging, or set a level it
  can't work out, and do not quiet httpx, it stops and shows the line to add.

Starting the service:
  The termux-services daemon starts with a new Termux session. If it is already
  running, this script starts the bot service and checks it. If you installed
  termux-services just now, open a new Termux session; the service starts then.
  The real test is a private /ping to your bot: getMe only proves the token.

Rollback scope:
  On ERR/INT, this script attempts file-level rollback for files it backed up in this run.
  Rollback does not uninstall packages, remove services, stop services, or revoke tokens.

Android/Termux caveat:
  Termux is not a VPS. Android can kill background apps. Termux:Boot can help later,
  but it does not guarantee uptime.
USAGE
}

log_line() {
  local message="$1"
  if [[ -n "$BOOTSTRAP_LOG_FILE" ]]; then
    printf '%s\n' "$message" | tee -a "$BOOTSTRAP_LOG_FILE"
  else
    printf '%s\n' "$message"
  fi
}

info() { log_line "[INFO] $*"; }
ok() { log_line "[PASS] $*"; }
warn() {
  WARNINGS+=("$*")
  log_line "[WARN] $*"
}
fail() {
  log_line "[FAIL] $*" >&2
  exit 1
}

# Parses supported CLI flags and exits 2 on unknown/invalid options without mutating state.
parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --bot-path)
        [[ $# -ge 2 ]] || { printf '[FAIL] --bot-path requires PATH\n' >&2; exit 2; }
        BOT_PATH="$2"
        shift 2
        ;;
      --bot-name)
        [[ $# -ge 2 ]] || { printf '[FAIL] --bot-name requires NAME\n' >&2; exit 2; }
        BOT_NAME="$2"
        shift 2
        ;;
      --minimal)
        MINIMAL=1
        shift
        ;;
      --replace-edited)
        REPLACE_EDITED=1
        shift
        ;;
      --allow-token-in-log)
        ALLOW_TOKEN_IN_LOG=1
        shift
        ;;
      --dry-run)
        DRY_RUN=1
        shift
        ;;
      --help|-h)
        usage
        exit 0
        ;;
      *)
        printf '[FAIL] Unknown option: %s\n\n' "$1" >&2
        usage >&2
        exit 2
        ;;
    esac
  done
}

is_termux() {
  [[ -d "/data/data/com.termux/files" && -n "${PREFIX:-}" && "${PREFIX}" == /data/data/com.termux/files/usr* ]]
}

require_termux_for_real_run() {
  if [[ "$DRY_RUN" -eq 0 ]] && ! is_termux; then
    fail "Real installation must run inside Termux. Use --dry-run for safe inspection outside Termux."
  fi
}

is_integer() { [[ "$1" =~ ^[0-9]+$ ]]; }

validate_timeout() {
  if ! is_integer "$HTTP_TIMEOUT"; then
    printf '[FAIL] HTTP_TIMEOUT must be an integer from 1 through 300. Got: %s\n' "$HTTP_TIMEOUT" >&2
    exit 1
  fi
  if (( HTTP_TIMEOUT < 1 || HTTP_TIMEOUT > 300 )); then
    printf '[FAIL] HTTP_TIMEOUT must be from 1 through 300 seconds. Got: %s\n' "$HTTP_TIMEOUT" >&2
    exit 1
  fi
}

expand_path() {
  local input="$1"
  case "$input" in
    "~") printf '%s\n' "$TERMUX_HOME" ;;
    "~/"*) printf '%s/%s\n' "$TERMUX_HOME" "${input#~/}" ;;
    *) printf '%s\n' "$input" ;;
  esac
}

# Path checks run before any package is installed, and they use Python, so a
# fresh Termux needs `pkg install python` before the first run.
find_python() {
  PYTHON_BIN="$(command -v python || command -v python3 || true)"
  if [[ -z "$PYTHON_BIN" ]]; then
    printf '[FAIL] Python is not installed yet. Run this first:\n  pkg install git python nano\nThen run the bootstrap again.\n' >&2
    exit 1
  fi
}

normalize_path_for_validation() {
  local raw="$1"
  local expanded
  expanded="$(expand_path "$raw")"
  if [[ "$expanded" != /* ]]; then
    expanded="${PWD}/${expanded}"
  fi
  "$PYTHON_BIN" - "$expanded" <<'PYTERMUX'
import os, sys
print(os.path.normpath(sys.argv[1]))
PYTERMUX
}

# Follows symlinks. Termux's own ~/storage/downloads, for example, points to
# shared storage, which the written path alone doesn't show.
resolve_path() {
  "$PYTHON_BIN" - "$1" <<'PYTERMUX'
import os, sys
print(os.path.realpath(sys.argv[1]))
PYTERMUX
}

# Restricts the logical bot/service name to a conservative runit-safe pattern.
validate_bot_name() {
  if [[ -z "$BOT_NAME" ]]; then
    printf '[FAIL] BOT_NAME cannot be empty.\n' >&2
    exit 1
  fi
  if [[ ! "$BOT_NAME" =~ ^[A-Za-z0-9][A-Za-z0-9_-]{1,62}$ ]]; then
    printf '[FAIL] BOT_NAME must use only letters, numbers, underscores, and hyphens, start with a letter/number, and be 2-63 characters.\n' >&2
    exit 1
  fi
  SERVICE_NAME="telegram-${BOT_NAME}"
}

# Rejects dangerous or shared-storage bot paths before any bot files or services are created.
validate_bot_path() {
  if [[ -z "$BOT_PATH" ]]; then
    printf '[FAIL] BOT_PATH cannot be empty.\n' >&2
    exit 1
  fi

  # The path goes into the service script in single quotes.
  if [[ "$BOT_PATH" == *"'"* || "$BOT_PATH" == *$'\n'* ]]; then
    printf '[FAIL] BOT_PATH must not contain an apostrophe or a line break: %s\n' "$BOT_PATH" >&2
    exit 1
  fi

  BOT_PATH="$(normalize_path_for_validation "$BOT_PATH")"
  if [[ "$BOT_PATH" == *"'"* || "$BOT_PATH" == *$'\n'* ]]; then
    printf '[FAIL] The full bot path must not contain an apostrophe or a line break: %s\n' "$BOT_PATH" >&2
    exit 1
  fi

  local real_path real_kit candidate
  real_path="$(resolve_path "$BOT_PATH")"
  real_kit="$(resolve_path "$KIT_DIR")"

  for candidate in "$BOT_PATH" "$real_path"; do
    case "$candidate" in
      /sdcard|/sdcard/*|/storage|/storage/*|*/storage/shared|*/storage/shared/*)
        printf '[FAIL] BOT_PATH must not be under shared storage or /sdcard: %s\n' "$candidate" >&2
        exit 1
        ;;
    esac
  done

  local dangerous_roots=("/" "${TERMUX_HOME}" "${TERMUX_PREFIX}" "/data" "/data/data" "${KIT_DIR}")
  local root
  for root in "${dangerous_roots[@]}"; do
    if [[ "$BOT_PATH" == "$root" || "$real_path" == "$(resolve_path "$root")" ]]; then
      printf '[FAIL] BOT_PATH points to a dangerous root: %s\n' "$BOT_PATH" >&2
      exit 1
    fi
  done

  if [[ "$BOT_PATH" == "${KIT_DIR}"/* || "$real_path" == "${real_kit}"/* ]]; then
    printf '[FAIL] BOT_PATH must not be inside the kit source directory: %s\n' "$BOT_PATH" >&2
    exit 1
  fi

  BACKUP_ROOT="${BOT_PATH}/.telegram-kit-backups"
  SERVICE_DIR="${SERVICE_ROOT}/${SERVICE_NAME}"
  SERVICE_LOG_DIR="${BOT_PATH}/logs/${SERVICE_NAME}"
}

validate_config() {
  validate_timeout
  validate_bot_name
  validate_bot_path
}

bool_word() { if [[ "$1" -eq 1 ]]; then printf 'yes'; else printf 'no'; fi; }

# Prints the planned actions without installing packages, writing files, creating services, or calling APIs.
print_dry_run() {
  cat <<PLAN
[DRY-RUN] Telegram Bot Termux Kit bootstrap plan

No files will be written.
No packages will be installed.
No virtual environment will be created.
No Telegram API call will be performed.
No runit service will be created or started.

Resolved configuration:
  BOT_PATH=${BOT_PATH}
  BOT_NAME=${BOT_NAME}
  SERVICE_NAME=${SERVICE_NAME}
  HTTP_TIMEOUT=${HTTP_TIMEOUT}
  minimal_mode=$(bool_word "$MINIMAL")
  replace_edited=$(bool_word "$REPLACE_EDITED")
  allow_token_in_log=$(bool_word "$ALLOW_TOKEN_IN_LOG")

Planned actions for a real run:
  1. Install required Python bot packages only.
  2. Copy template files from ${TEMPLATE_DIR}. An edited bot.py,
     requirements.txt or README.md is kept unless --replace-edited is given.
     Stop if your own bot.py would write the token to the service log.
  3. Preserve operator-created .env if it exists.
  4. Create venv under BOT_PATH/venv.
  5. Install requirements from BOT_PATH/requirements.txt.
  6. Require operator-created BOT_PATH/.env before API check.
  7. Validate BOT_TOKEN without printing it.
  8. Perform Telegram getMe connectivity check.
  9. Register runit service only after getMe succeeds.
  10. Start the service if the termux-services daemon is running, then check it.
  11. Write state JSON without secrets.

Operator-created .env:
  The bootstrap does not create .env automatically. After template deployment,
  copy .env.example to .env, set BOT_TOKEN privately, then rerun the bootstrap.

Service gate:
  No successful Telegram API check means no service registration and no reboot
  crash loop.

Rollback:
  File restore only; not package uninstall, service removal, service stop, or token revocation.
PLAN
}

init_logging() {
  mkdir -p "$BOOTSTRAP_LOG_DIR" "$STATE_DIR"
  BOOTSTRAP_LOG_FILE="${BOOTSTRAP_LOG_DIR}/telegram-bot-bootstrap-$(date +%Y%m%d-%H%M%S).log"
  : > "$BOOTSTRAP_LOG_FILE"
  chmod 600 "$BOOTSTRAP_LOG_FILE"
}

# Backs up managed files while intentionally skipping .env so secrets are never copied by the bootstrap.
backup_file_without_env() {
  local target="$1"
  [[ "$(basename "$target")" == ".env" ]] && return 0
  mkdir -p "$BACKUP_ROOT"
  local safe backup
  safe="$(printf '%s' "$target" | sed 's#/#__#g')"
  backup="${BACKUP_ROOT}/${safe}.$(date +%Y%m%d-%H%M%S).bak"
  if [[ -e "$target" ]]; then
    cp -a "$target" "$backup"
    chmod go-rwx "$backup" 2>/dev/null || true
    ROLLBACK_PAIRS+=("${target}|${backup}")
  else
    ROLLBACK_PAIRS+=("${target}|__MISSING__")
  fi
}

register_cleanup_file() {
  local tmp_path="$1"
  [[ -n "$tmp_path" ]] || return 0
  CLEANUP_FILES+=("$tmp_path")
}

cleanup_temp_files() {
  local tmp_path
  for tmp_path in "${CLEANUP_FILES[@]}"; do
    [[ -n "$tmp_path" ]] || continue
    rm -f "$tmp_path" 2>/dev/null || true
  done
}

# Restores files recorded during this run only; it does not uninstall packages or remove services.
rollback_files() {
  [[ "${#ROLLBACK_PAIRS[@]}" -gt 0 ]] || return 0
  log_line "[WARN] Attempting file-level rollback for files touched in this run."
  local pair target backup
  for pair in "${ROLLBACK_PAIRS[@]}"; do
    target="${pair%%|*}"
    backup="${pair#*|}"
    if [[ "$backup" == "__MISSING__" ]]; then
      rm -f "$target" 2>/dev/null || true
    elif [[ -e "$backup" ]]; then
      mkdir -p "$(dirname "$target")"
      cp -a "$backup" "$target" 2>/dev/null || true
    fi
  done
}

# ERR/INT trap handler; runs rollback then tmpfile cleanup before exiting with the original exit code.
on_error() {
  local exit_code=$?
  log_line "[FAIL] Bootstrap failed or was interrupted with exit code ${exit_code}."
  rollback_files
  cleanup_temp_files
  log_line "[INFO] Rollback scope: file restore only; packages, services, and tokens may need manual cleanup."
  exit "$exit_code"
}

# Installs the required Termux packages and keeps component installs aligned with selected flags.
install_packages() {
  info "Running package update."
  pkg update -y
  if ! pkg upgrade -y; then
    warn "pkg upgrade failed; continuing because required package installation still determines success."
  fi
  local -a packages=(python python-pip git curl jq termux-services coreutils ca-certificates)
  info "Installing required Telegram bot packages."
  pkg install -y "${packages[@]}"
  ok "Required Telegram bot packages installed."
}

# Copies a managed template file through a registered temp file while preserving .env separately.
write_file_managed() {
  local source="$1" target="$2" mode="$3"
  mkdir -p "$(dirname "$target")"
  backup_file_without_env "$target"
  local tmp
  tmp="$(mktemp)"
  register_cleanup_file "$tmp"
  cp "$source" "$tmp"
  chmod "$mode" "$tmp"
  mv "$tmp" "$target"
}

file_sha256() { sha256sum "$1" | awk '{print $1}'; }

is_shipped_template() {
  local name="$1" file="$2" hash entry
  hash="$(file_sha256 "$file")"
  for entry in "${SHIPPED_TEMPLATE_HASHES[@]}"; do
    if [[ "$entry" == "${name}:${hash}" ]]; then
      return 0
    fi
  done
  return 1
}

# Files people are expected to edit (bot.py, requirements.txt, README.md).
# A missing file, or one that still matches a template this kit shipped, gets
# the current template. An edited file is kept unless --replace-edited is given.
deploy_user_file() {
  local source="$1" target="$2" mode="$3" name
  name="$(basename "$target")"
  if [[ ! -f "$target" ]]; then
    write_file_managed "$source" "$target" "$mode"
    return 0
  fi
  if [[ "$(file_sha256 "$source")" == "$(file_sha256 "$target")" ]]; then
    chmod "$mode" "$target"
    return 0
  fi
  if ! is_shipped_template "$name" "$target"; then
    if [[ "$REPLACE_EDITED" -eq 0 ]]; then
      warn "Kept your edited ${name}. The new template is ${source}; rerun with --replace-edited to replace it (your copy is backed up first)."
      return 0
    fi
    info "Replacing your edited ${name} (--replace-edited). Backup: ${BACKUP_ROOT}"
  fi
  write_file_managed "$source" "$target" "$mode"
}

# Appends required secret/runtime ignore entries without deleting operator-added lines.
append_gitignore_entries() {
  local gitignore_file="${BOT_PATH}/.gitignore"
  local -a required_entries=(".env" "venv/" "__pycache__/" "*.pyc" "*.pyo" "logs/")
  mkdir -p "$(dirname "$gitignore_file")"
  backup_file_without_env "$gitignore_file"
  touch "$gitignore_file"
  chmod 600 "$gitignore_file"
  local entry
  for entry in "${required_entries[@]}"; do
    if ! awk -v wanted="$entry" '{gsub(/^[ \t]+|[ \t]+$/, "", $0); if ($0 == wanted) found=1} END {exit(found ? 0 : 1)}' "$gitignore_file"; then
      printf '%s\n' "$entry" >> "$gitignore_file"
    fi
  done
}

# Says whether a bot.py keeps httpx's request lines, which contain the bot token,
# out of its log. It only reads the files and never runs them. Exit codes:
# 0 fine, 3 the token would be logged, 4 can't tell.
check_httpx_logging() {
  "$PYTHON_BIN" - "$1" <<'PYTERMUX'
import ast, os, sys

LOUD, QUIET = {"INFO", "DEBUG", "NOTSET"}, {"WARNING", "WARN", "ERROR", "CRITICAL", "FATAL"}


def level(node):
    name = None
    if isinstance(node, ast.Attribute):
        name = node.attr
    elif isinstance(node, ast.Name):
        name = node.id
    elif isinstance(node, ast.Constant):
        name = node.value.upper() if isinstance(node.value, str) else node.value
    if isinstance(name, int):
        return "quiet" if name >= 30 else "loud"
    return "loud" if name in LOUD else "quiet" if name in QUIET else "unknown"


def called(node):
    return getattr(node.func, "attr", getattr(node.func, "id", "")) if isinstance(node, ast.Call) else ""


def main(start):
    folder, todo, seen, trees = os.path.dirname(start), [start], set(), []
    while todo:
        path = todo.pop()
        if path in seen or not os.path.isfile(path):
            continue
        seen.add(path)
        try:
            with open(path, "rb") as handle:
                tree = ast.parse(handle.read())
        except (SyntaxError, ValueError, OSError):
            return 4
        trees.append(tree)
        for node in ast.walk(tree):
            names = []
            if isinstance(node, ast.Import):
                names = [alias.name for alias in node.names]
            elif isinstance(node, ast.ImportFrom):
                base = node.module or ""
                names = [base] + [(base + "." + alias.name).strip(".") for alias in node.names]
            for name in filter(None, names):
                place = os.path.join(folder, *name.split("."))
                todo += [place + ".py", os.path.join(place, "__init__.py")]
    nodes = [node for tree in trees for node in ast.walk(tree)]
    roots = set()
    for node in nodes:
        if isinstance(node, ast.Assign) and called(node.value) == "getLogger" and not node.value.args:
            roots |= {target.id for target in node.targets if isinstance(target, ast.Name)}
    found, httpx = {"quiet"}, False
    for node in nodes:
        if isinstance(node, ast.Constant) and node.value == "httpx":
            httpx = True
        name = called(node)
        if name == "basicConfig":
            given = [k.value for k in node.keywords if k.arg == "level"]
            if any(k.arg is None for k in node.keywords):
                found.add("unknown")
            found.update(level(value) for value in given)
        elif name in ("dictConfig", "fileConfig"):
            found.add("unknown")
        elif name == "setLevel" and node.args and isinstance(node.func, ast.Attribute):
            owner = node.func.value
            if called(owner) == "getLogger" and owner.args:
                target = owner.args[0]
                if isinstance(target, ast.Constant) and target.value == "httpx" and level(node.args[0]) == "loud":
                    return 3
            elif (called(owner) == "getLogger" or getattr(owner, "attr", "") == "root"
                  or getattr(owner, "id", "") in roots):
                found.add(level(node.args[0]))
    if httpx:
        return 0
    return 3 if "loud" in found else 4 if "unknown" in found else 0


sys.exit(main(os.path.abspath(sys.argv[1])))
PYTERMUX
}

# An edited bot.py is kept, and one from v1.0.0 lets httpx log the token. The
# service passes Python's log on to a file, so stop before anything is registered.
require_token_free_log() {
  local rc=0 reason
  check_httpx_logging "${BOT_PATH}/bot.py" || rc=$?
  [[ "$rc" -ne 0 ]] || return 0
  case "$rc" in
    3) reason="Your bot.py would write the bot token to the service log: its logging lets the httpx library log every request URL, and those URLs contain the token." ;;
    *) reason="This script can't tell whether your bot.py keeps the bot token out of the service log." ;;
  esac
  if [[ "$ALLOW_TOKEN_IN_LOG" -eq 1 ]]; then
    warn "${reason} Going on because of --allow-token-in-log."
    return 0
  fi
  log_line "[FAIL] ${reason}" >&2
  cat <<NEXT >&2

Add this line to ${BOT_PATH}/bot.py, below the lines that set up logging:

  logging.getLogger("httpx").setLevel(logging.WARNING)

Then run this bootstrap again. If you know that the token stays out of the log,
add --allow-token-in-log instead.

No service was registered or restarted in this run.
NEXT
  exit 1
}

# Deploys the Python bot template to BOT_PATH without creating or overwriting the operator .env.
deploy_template() {
  [[ -d "$TEMPLATE_DIR" ]] || fail "Template directory missing: ${TEMPLATE_DIR}"
  mkdir -p "$BOT_PATH" "$BACKUP_ROOT"
  chmod 700 "$BOT_PATH"
  deploy_user_file "${TEMPLATE_DIR}/bot.py" "${BOT_PATH}/bot.py" 700
  deploy_user_file "${TEMPLATE_DIR}/requirements.txt" "${BOT_PATH}/requirements.txt" 600
  write_file_managed "${TEMPLATE_DIR}/.env.example" "${BOT_PATH}/.env.example" 600
  deploy_user_file "${TEMPLATE_DIR}/README.md" "${BOT_PATH}/README.md" 600
  append_gitignore_entries
  TEMPLATE_STATUS="deployed"
  ok "Template deployed to BOT_PATH without creating or overwriting .env."
}

# Creates the Python venv, upgrades pip, and installs requirements; pip failure exits before service registration.
create_venv_and_install_requirements() {
  python -m venv "${BOT_PATH}/venv"
  PYTHON_VERSION="$("${BOT_PATH}/venv/bin/python" -c 'import sys; print(".".join(map(str, sys.version_info[:3])))')"
  "${BOT_PATH}/venv/bin/python" -m pip install --upgrade pip
  "${BOT_PATH}/venv/bin/python" -m pip install -r "${BOT_PATH}/requirements.txt"
  REQUIREMENTS_STATUS="installed"
  ok "Virtual environment created and requirements installed."
}

# Treats missing .env as pre-configuration and stops before API/service registration.
ensure_env_file_exists_and_private() {
  local env_file="${BOT_PATH}/.env"
  if [[ ! -f "$env_file" ]]; then
    cat <<NEXT >&2
[FAIL] Missing operator-created .env file.

Next safe steps:
  cd "${BOT_PATH}"
  cp .env.example .env
  chmod 600 .env
  edit .env and replace BOT_TOKEN=replace_me with your BotFather token
  rerun this bootstrap

No service was registered. This prevents reboot/startup crash loops.
NEXT
    exit 1
  fi
  chmod 600 "$env_file"
}

# Sources .env with xtrace disabled and validates BOT_TOKEN without printing or logging it.
validate_env_token_safely() {
  { set +x; } 2>/dev/null || true
  local env_file="${BOT_PATH}/.env" bot_name="$BOT_NAME"
  set -a
  # shellcheck disable=SC1090
  . "$env_file"
  set +a
  # .env.example has a BOT_NAME line too. --bot-name decides.
  BOT_NAME="$bot_name"
  if [[ -z "${BOT_TOKEN:-}" ]]; then
    fail ".env exists but BOT_TOKEN is empty or missing. No service was registered."
  fi
  if [[ "${BOT_TOKEN}" == "replace_me" ]]; then
    fail ".env still contains BOT_TOKEN=replace_me. Replace it with the real private token. No service was registered."
  fi
  if [[ ! "${BOT_TOKEN}" =~ ^[0-9]{8,}:[A-Za-z0-9_-]{30,}$ ]]; then
    fail "BOT_TOKEN looks malformed. Check it privately against BotFather. No service was registered."
  fi
}

# Performs the token-safe Telegram getMe gate before any runit service can be registered.
telegram_getme_check() {
  { set +x; } 2>/dev/null || true
  local token="${BOT_TOKEN:?}"
  local curl_config response_file
  curl_config="$(mktemp)"
  register_cleanup_file "$curl_config"
  response_file="$(mktemp)"
  register_cleanup_file "$response_file"
  chmod 600 "$curl_config" "$response_file"
  {
    printf 'url = "https://api.telegram.org/bot%s/getMe"\n' "$token"
    printf 'silent\nshow-error\nfail\n'
    printf 'max-time = %s\n' "$HTTP_TIMEOUT"
    printf 'output = "%s"\n' "$response_file"
  } > "$curl_config"
  if ! curl --config "$curl_config" >/dev/null 2>&1; then
    rm -f "$curl_config" "$response_file"
    API_STATUS="failed"
    cat <<FAILMSG >&2
[FAIL] Telegram API getMe check failed.

Likely causes:
  - .env is missing
  - BOT_TOKEN is still the placeholder
  - BOT_TOKEN is invalid
  - network is unavailable
  - Telegram API is temporarily unavailable

No service was registered.
FAILMSG
    exit 1
  fi
  rm -f "$curl_config"
  if ! jq -e '.ok == true and .result.is_bot == true' "$response_file" >/dev/null 2>&1; then
    rm -f "$response_file"
    API_STATUS="failed"
    fail "Telegram API replied, but getMe did not confirm a valid bot. No service was registered."
  fi
  rm -f "$response_file"
  API_STATUS="passed"
  ok "Telegram API getMe check passed."
}

# Creates runit service/log scripts only after API_STATUS confirms getMe success.
create_service_after_gate() {
  [[ "$API_STATUS" == "passed" ]] || fail "Internal gate violation: service creation attempted before API success."
  mkdir -p "$SERVICE_DIR/log" "$SERVICE_LOG_DIR"
  chmod 700 "$SERVICE_LOG_DIR"
  # A "down" file keeps runsvdir from starting a half-written service.
  # start_service removes it once both run scripts are in place.
  : > "${SERVICE_DIR}/down"
  local run_file="${SERVICE_DIR}/run" log_run_file="${SERVICE_DIR}/log/run"
  backup_file_without_env "$run_file"
  cat > "$run_file" <<RUN
#!/data/data/com.termux/files/usr/bin/sh
# Termux runit executes this file directly; the absolute POSIX sh path matches Termux's stable prefix.
# Python logs to stderr; the log service only reads stdout.
exec 2>&1
set -eu
BOT_PATH='${BOT_PATH}'
ENV_FILE="\${BOT_PATH}/.env"
if [ ! -f "\$ENV_FILE" ]; then
  echo "[FAIL] .env missing; refusing to start bot."
  exit 1
fi
set -a
. "\$ENV_FILE"
set +a
if [ -z "\${BOT_TOKEN:-}" ] || [ "\${BOT_TOKEN:-}" = "replace_me" ]; then
  echo "[FAIL] BOT_TOKEN missing, empty, or placeholder; refusing to start bot."
  exit 1
fi
cd "\$BOT_PATH"
exec "\$BOT_PATH/venv/bin/python" "\$BOT_PATH/bot.py"
RUN
  chmod 700 "$run_file"
  backup_file_without_env "$log_run_file"
  cat > "$log_run_file" <<LOGRUN
#!/data/data/com.termux/files/usr/bin/sh
exec svlogd -tt '${SERVICE_LOG_DIR}'
LOGRUN
  chmod 700 "$log_run_file"
  SERVICE_STATUS="registered"
  ok "runit service registered after successful API gate: ${SERVICE_NAME}"
}

service_daemon_running() {
  local pidfile="${TERMUX_PREFIX}/var/run/service-daemon.pid" pid
  [[ -f "$pidfile" ]] || return 1
  pid="$(cat "$pidfile" 2>/dev/null || true)"
  [[ "$pid" =~ ^[0-9]+$ ]] || return 1
  kill -0 "$pid" 2>/dev/null
}

# Enables the service the way sv-enable does (no "down" file, then sv up).
# A bot that is already running is restarted, so it picks up a new token or
# bot.py; "sv up" would leave the old process running.
# termux-services starts its daemon (runsvdir) from a new Termux session, so
# right after `pkg install termux-services` there is nothing to start it yet.
start_service() {
  rm -f "${SERVICE_DIR}/down"
  SERVICE_STATUS="enabled"
  if ! service_daemon_running; then
    warn "The termux-services daemon is not running in this session yet. Open a new Termux session; the bot service starts on its own there."
    return 0
  fi
  # runsvdir looks for new service folders every few seconds.
  local _
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    if sv status "$SERVICE_DIR" >/dev/null 2>&1; then
      break
    fi
    sleep 1
  done
  local action="up"
  if [[ "$(sv status "$SERVICE_DIR" 2>/dev/null || true)" == run:* ]]; then
    action="restart"
  fi
  if ! sv "$action" "$SERVICE_DIR" >/dev/null 2>&1; then
    warn "Could not ${action} the service yet. Open a new Termux session, then run: sv ${action} ${SERVICE_NAME}"
    return 0
  fi
  sleep 3
  if sv status "$SERVICE_DIR" 2>/dev/null | grep -q '^run:'; then
    SERVICE_STATUS="running"
    ok "runit reports the bot service running: ${SERVICE_NAME}"
  else
    warn "runit does not report the service running yet. Check: sv status ${SERVICE_NAME}, and the log in ${SERVICE_LOG_DIR}/current"
  fi
}

json_escape() {
  local input="$1"
  input="${input//\\/\\\\}"
  input="${input//\"/\\\"}"
  input="${input//$'\n'/\\n}"
  input="${input//$'\r'/\\r}"
  input="${input//$'\t'/\\t}"
  printf '%s' "$input"
}

# Serializes shell arrays into JSON string arrays for state output.
json_array() {
  local -n arr_ref=$1
  local first=1 item
  printf '['
  for item in "${arr_ref[@]}"; do
    [[ "$first" -eq 0 ]] && printf ','
    first=0
    printf '"%s"' "$(json_escape "$item")"
  done
  printf ']'
}

# Writes parseable state JSON through a temporary file and excludes secrets by design.
write_state_json() {
  mkdir -p "$STATE_DIR"
  local tmp="${STATE_FILE}.tmp"
  {
    printf '{\n'
    printf '  "kit": "termux-telegram-bot",\n'
    printf '  "version": "%s",\n' "$(json_escape "$KIT_VERSION")"
    printf '  "bot_path": "%s",\n' "$(json_escape "$BOT_PATH")"
    printf '  "bot_name": "%s",\n' "$(json_escape "$BOT_NAME")"
    printf '  "service_name": "%s",\n' "$(json_escape "$SERVICE_NAME")"
    printf '  "python_version": "%s",\n' "$(json_escape "$PYTHON_VERSION")"
    printf '  "requirements_status": "%s",\n' "$(json_escape "$REQUIREMENTS_STATUS")"
    printf '  "template_deployment_status": "%s",\n' "$(json_escape "$TEMPLATE_STATUS")"
    printf '  "api_connectivity_status": "%s",\n' "$(json_escape "$API_STATUS")"
    printf '  "service_registration_status": "%s",\n' "$(json_escape "$SERVICE_STATUS")"
    printf '  "warnings": '
    json_array WARNINGS
    printf ',\n'
    printf '  "generated_at": "%s"\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    printf '}\n'
  } > "$tmp"
  python -m json.tool "$tmp" >/dev/null
  mv "$tmp" "$STATE_FILE"
  chmod 600 "$STATE_FILE"
  ok "State JSON written without secrets: ${STATE_FILE}"
}

# Prints beginner-safe next steps and Android/Termux caveats without claiming uptime guarantees.
final_summary() {
  cat <<SUMMARY | tee -a "$BOOTSTRAP_LOG_FILE"

============================================================
Telegram Bot Termux Kit bootstrap complete
============================================================

BOT_PATH:     ${BOT_PATH}
BOT_NAME:     ${BOT_NAME}
Service name: ${SERVICE_NAME}
State file:   ${STATE_FILE}
Log path:     ${SERVICE_LOG_DIR}
Service:      ${SERVICE_STATUS}

Next steps:
  1. If the service is not running yet (for example, termux-services was
     installed just now), open a new Termux session. The service daemon
     starts there, and so does your bot service.
  2. Check it:            sv status ${SERVICE_NAME}
     If it says "down":   sv-enable ${SERVICE_NAME}
  3. Open your bot in Telegram, in a private chat, and send /ping.
     A "pong" reply is the real test. getMe only proved the token works.
  4. Watch the log:       tail -f "${SERVICE_LOG_DIR}/current"
  5. After editing bot.py, restart it:   sv restart ${SERVICE_NAME}

Android/Termux caveat:
  Termux is not a VPS. Android can kill background apps. Termux:Boot can help
  later, but it does not guarantee uptime.
SUMMARY
}

# Coordinates validation, dry-run exit, real-run setup, traps, provisioning steps, and final summary.
main() {
  parse_args "$@"
  find_python
  validate_config
  if [[ "$DRY_RUN" -eq 1 ]]; then
    print_dry_run
    exit 0
  fi
  require_termux_for_real_run
  init_logging
  trap on_error ERR INT
  trap cleanup_temp_files EXIT
  info "Starting Telegram Bot Termux Kit bootstrap."
  install_packages
  deploy_template
  require_token_free_log
  create_venv_and_install_requirements
  ensure_env_file_exists_and_private
  validate_env_token_safely
  telegram_getme_check
  create_service_after_gate
  start_service
  write_state_json
  final_summary
}

main "$@"
