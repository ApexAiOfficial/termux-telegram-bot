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

usage() {
  cat <<'USAGE'
telegram-api-check.sh

Safely validates BOT_PATH/.env and Telegram getMe connectivity.

Options:
  --bot-path PATH   Deployed bot directory. Default: ~/telegram-bot or BOT_PATH.
  --bot-name NAME   Logical bot/service name. Default: telegram-bot or BOT_NAME.
  --help            Show this help.

Environment:
  BOT_PATH          Deployed bot directory when --bot-path is not used.
  BOT_NAME          Bot/service name when --bot-name is not used.
  HTTP_TIMEOUT      curl timeout in seconds. Default: 8.

Token safety:
  BOT_TOKEN is read only from BOT_PATH/.env.
  BOT_TOKEN is never accepted as a command-line argument.
  This script never prints the full API URL.
USAGE
}

info(){ printf '[INFO] %s\n' "$*"; }
pass(){ printf '[PASS] %s\n' "$*"; }
warn(){ printf '[WARN] %s\n' "$*"; }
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
  if [[ ! "$BOT_NAME" =~ ^[A-Za-z0-9][A-Za-z0-9_-]{1,62}$ ]]; then
    fail "BOT_NAME must be service-safe: letters, numbers, underscores, and hyphens only."
  fi
  SERVICE_NAME="telegram-${BOT_NAME}"
  BOT_PATH="$(normalize_path "$BOT_PATH")"
  if ! is_integer "$HTTP_TIMEOUT" || (( HTTP_TIMEOUT < 1 || HTTP_TIMEOUT > 300 )); then
    fail "HTTP_TIMEOUT must be an integer from 1 through 300."
  fi
}

load_token() {
  { set +x; } 2>/dev/null || true
  local env_file="${BOT_PATH}/.env"
  [[ -f "$env_file" ]] || fail "Missing ${env_file}. Copy .env.example to .env, set BOT_TOKEN privately, chmod 600 .env, then retry."
  chmod 600 "$env_file" 2>/dev/null || warn "Could not chmod .env to 600; check permissions manually."
  set -a
  # shellcheck disable=SC1090
  . "$env_file"
  set +a
  [[ -n "${BOT_TOKEN:-}" ]] || fail "BOT_TOKEN is missing or empty in .env."
  [[ "${BOT_TOKEN}" != "replace_me" ]] || fail "BOT_TOKEN is still the placeholder value."
  [[ "${BOT_TOKEN}" =~ ^[0-9]{8,}:[A-Za-z0-9_-]{30,}$ ]] || fail "BOT_TOKEN looks malformed. Check it privately against BotFather."
}

telegram_getme() {
  { set +x; } 2>/dev/null || true
  command -v curl >/dev/null 2>&1 || fail "curl is required."
  command -v jq >/dev/null 2>&1 || fail "jq is required for conservative API response validation."

  # Not local: the EXIT trap runs after this function has returned, and the
  # curl config holds the token.
  CURL_CONFIG=""
  RESPONSE_FILE=""
  trap 'rm -f "$CURL_CONFIG" "$RESPONSE_FILE"' EXIT
  CURL_CONFIG="$(mktemp)"
  RESPONSE_FILE="$(mktemp)"
  chmod 600 "$CURL_CONFIG" "$RESPONSE_FILE"

  {
    printf 'url = "https://api.telegram.org/bot%s/getMe"\n' "$BOT_TOKEN"
    printf 'silent\n'
    printf 'show-error\n'
    printf 'fail\n'
    printf 'max-time = %s\n' "$HTTP_TIMEOUT"
    printf 'output = "%s"\n' "$RESPONSE_FILE"
  } > "$CURL_CONFIG"

  if ! curl --config "$CURL_CONFIG" >/dev/null 2>&1; then
    fail "Telegram getMe failed. Likely causes: missing .env, placeholder token, invalid token, network unavailable, or Telegram unavailable."
  fi

  if jq -e '.ok == true and .result.is_bot == true' "$RESPONSE_FILE" >/dev/null 2>&1; then
    pass "Telegram API getMe confirmed a valid bot."
  else
    fail "Telegram replied, but getMe did not confirm a valid bot."
  fi
}

main(){
  parse_args "$@"
  validate_common
  info "Checking Telegram API connectivity for BOT_PATH=${BOT_PATH}"
  load_token
  telegram_getme
}

main "$@"
