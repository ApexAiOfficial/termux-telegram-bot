#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'
umask 077

BOT_PATH="${BOT_PATH:-${HOME:-}/telegram-bot}"
BOT_NAME="${BOT_NAME:-telegram-bot}"
HTTP_TIMEOUT="${HTTP_TIMEOUT:-8}"
TERMUX_PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
SERVICE_ROOT="${TERMUX_PREFIX}/var/service"
SERVICE_NAME=""
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
FAILURES=0
WARNINGS=0

usage() {
  cat <<'USAGE'
bot-health.sh

Performs local runtime health checks for a deployed Telegram bot.

Options:
  --bot-path PATH   Deployed bot directory. Default: ~/telegram-bot or BOT_PATH.
  --bot-name NAME   Logical bot/service name. Default: telegram-bot or BOT_NAME.
  --help            Show this help.

Recent logs do not prove the bot is healthy. A restart loop can also create fresh logs.
USAGE
}

info(){ printf '[INFO] %s\n' "$*"; }
pass(){ printf '[PASS] %s\n' "$*"; }
warn(){ WARNINGS=$((WARNINGS+1)); printf '[WARN] %s\n' "$*"; }
fail_check(){ FAILURES=$((FAILURES+1)); printf '[FAIL] %s\n' "$*" >&2; }
fail(){ printf '[FAIL] %s\n' "$*" >&2; exit 1; }

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --bot-path) [[ $# -ge 2 ]] || fail "--bot-path requires PATH"; BOT_PATH="$2"; shift 2 ;;
      --bot-name) [[ $# -ge 2 ]] || fail "--bot-name requires NAME"; BOT_NAME="$2"; shift 2 ;;
      --help|-h) usage; exit 0 ;;
      *) printf '[FAIL] Unknown option: %s\n' "$1" >&2; exit 2 ;;
    esac
  done
}

is_integer(){ [[ "$1" =~ ^[0-9]+$ ]]; }

normalize_path() {
  local raw="$1"
  [[ -n "$raw" ]] || fail "BOT_PATH cannot be empty."
  case "$raw" in "~") raw="${HOME:-}" ;; "~/"*) raw="${HOME:-}/${raw#~/}" ;; esac
  if [[ "$raw" != /* ]]; then raw="${PWD}/${raw}"; fi
  python - "$raw" <<'PY'
import os, sys
print(os.path.normpath(sys.argv[1]))
PY
}

validate_common() {
  [[ "$BOT_NAME" =~ ^[A-Za-z0-9][A-Za-z0-9_-]{1,62}$ ]] || fail "BOT_NAME must be service-safe."
  BOT_PATH="$(normalize_path "$BOT_PATH")"
  SERVICE_NAME="telegram-${BOT_NAME}"
  if ! is_integer "$HTTP_TIMEOUT" || (( HTTP_TIMEOUT < 1 || HTTP_TIMEOUT > 300 )); then
    fail "HTTP_TIMEOUT must be an integer from 1 through 300."
  fi
}

mode_private_enough() {
  local path="$1"
  python - "$path" <<'PY'
import os, stat, sys
mode = stat.S_IMODE(os.stat(sys.argv[1]).st_mode)
sys.exit(0 if (mode & 0o077) == 0 else 1)
PY
}

validate_env_safely() {
  { set +x; } 2>/dev/null || true
  local env_file="${BOT_PATH}/.env"
  if [[ ! -f "$env_file" ]]; then
    fail_check "Missing .env. Copy .env.example to .env and set BOT_TOKEN privately."
    return
  fi
  if mode_private_enough "$env_file"; then
    pass ".env permissions are private enough."
  else
    fail_check ".env is group/world-readable. Use: chmod 600 \"${env_file}\""
  fi

  set -a
  # shellcheck disable=SC1090
  . "$env_file"
  set +a

  if [[ -z "${BOT_TOKEN:-}" ]]; then
    fail_check "BOT_TOKEN is missing or empty."
  elif [[ "${BOT_TOKEN}" == "replace_me" ]]; then
    fail_check "BOT_TOKEN is still the placeholder value."
  elif [[ ! "${BOT_TOKEN}" =~ ^[0-9]{8,}:[A-Za-z0-9_-]{30,}$ ]]; then
    fail_check "BOT_TOKEN looks malformed."
  else
    pass "BOT_TOKEN is present and shape looks valid."
  fi
}

check_getme_if_possible() {
  local helper="${SCRIPT_DIR}/telegram-api-check.sh"

  # Telegram API connectivity is a required health check. It is not optional
  # because a valid-looking token can still be invalid, revoked, or blocked by
  # network/API problems.
  if [[ ! -x "$helper" ]]; then
    fail_check "telegram-api-check.sh was not found next to bot-health.sh; API connectivity could not be verified."
    return
  fi

  if "$helper" --bot-path "$BOT_PATH" --bot-name "$BOT_NAME" >/dev/null; then
    pass "Telegram API getMe helper passed."
  else
    fail_check "Telegram API getMe helper failed."
  fi
}

# Checks what pip actually installed in the venv, not the text of
# requirements.txt: the template allows any python-telegram-bot 22.x.
check_installed_ptb() {
  local py="${BOT_PATH}/venv/bin/python" version
  [[ -x "$py" ]] || return 0
  if ! version="$("$py" -c 'import importlib.metadata as m; print(m.version("python-telegram-bot"))' 2>/dev/null)"; then
    fail_check "python-telegram-bot is not installed in the venv. Run scripts/bot-update.sh or the bootstrap again."
    return
  fi
  if [[ "$version" =~ ^22\. ]]; then
    pass "python-telegram-bot ${version} is installed (the template expects 22.x)."
  else
    fail_check "python-telegram-bot ${version} is installed; the template bot.py is written for 22.x."
  fi
}

check_log_freshness() {
  local log_file="${BOT_PATH}/logs/${SERVICE_NAME}/current"
  if [[ ! -f "$log_file" ]]; then
    warn "No service log file found. This may be normal before service start."
    return
  fi
  local rc=0
  python - "$log_file" <<'PY' || rc=$?
import os, sys, time
path = sys.argv[1]
age = time.time() - os.path.getmtime(path)
print(f"[INFO] Log file age seconds: {int(age)}")
if age > 3600:
    sys.exit(2)
PY
  if [[ "$rc" -eq 0 ]]; then
    pass "Service log file was updated recently."
  else
    warn "Service log file is older than one hour. That is normal for a bot that had nothing to report."
  fi
  info "Recent logs do not prove the bot is healthy; restart loops can also create fresh logs."
}

main(){
  parse_args "$@"
  validate_common

  [[ -d "$BOT_PATH" ]] && pass "BOT_PATH exists." || fail_check "BOT_PATH missing."
  [[ -f "${BOT_PATH}/bot.py" ]] && pass "bot.py exists." || fail_check "bot.py missing."
  [[ -x "${BOT_PATH}/venv/bin/python" ]] && pass "venv Python exists." || fail_check "venv Python missing."
  if [[ -f "${BOT_PATH}/requirements.txt" ]]; then
    pass "requirements.txt exists."
  else
    fail_check "requirements.txt missing."
  fi
  check_installed_ptb

  validate_env_safely
  check_getme_if_possible

  local service_dir="${SERVICE_ROOT}/${SERVICE_NAME}"
  if [[ -d "$service_dir" ]]; then
    pass "runit service directory exists."
    if command -v sv >/dev/null 2>&1; then
      if sv status "$service_dir" | grep -q '^run:'; then
        pass "runit reports service running."
      else
        fail_check "runit service is not reported running."
      fi
    else
      warn "sv not available; service status not checked."
    fi
  else
    fail_check "runit service directory missing."
  fi

  check_log_freshness

  if [[ "$FAILURES" -eq 0 ]]; then
    pass "Required health checks passed."
    exit 0
  fi
  printf '[FAIL] Health check failures: %s\n' "$FAILURES" >&2
  exit 1
}

main "$@"
