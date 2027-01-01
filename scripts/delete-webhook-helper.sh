#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'
umask 077

BOT_PATH="${BOT_PATH:-${HOME:-}/telegram-bot}"
BOT_NAME="${BOT_NAME:-telegram-bot}"
HTTP_TIMEOUT="${HTTP_TIMEOUT:-8}"
DROP_PENDING_UPDATES=0

usage() {
  cat <<'USAGE'
delete-webhook-helper.sh

Safely calls Telegram deleteWebhook so long polling can work.

Options:
  --bot-path PATH          Deployed bot directory. Default: ~/telegram-bot or BOT_PATH.
  --bot-name NAME          Logical bot/service name. Default: telegram-bot or BOT_NAME.
  --drop-pending-updates   Also ask Telegram to drop pending updates. Default is false.
  --help                   Show this help.

This is delete-only. It does not set up webhook mode.
BOT_TOKEN is read only from BOT_PATH/.env and is never printed.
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
      --drop-pending-updates) DROP_PENDING_UPDATES=1; shift ;;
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
  if ! is_integer "$HTTP_TIMEOUT" || (( HTTP_TIMEOUT < 1 || HTTP_TIMEOUT > 300 )); then
    fail "HTTP_TIMEOUT must be an integer from 1 through 300."
  fi
}

load_token() {
  { set +x; } 2>/dev/null || true
  local env_file="${BOT_PATH}/.env"
  [[ -f "$env_file" ]] || fail "Missing ${env_file}. Create it from .env.example and retry."
  chmod 600 "$env_file" 2>/dev/null || warn "Could not chmod .env to 600; check permissions manually."
  set -a
  # shellcheck disable=SC1090
  . "$env_file"
  set +a
  [[ -n "${BOT_TOKEN:-}" ]] || fail "BOT_TOKEN is missing or empty in .env."
  [[ "${BOT_TOKEN}" != "replace_me" ]] || fail "BOT_TOKEN is still the placeholder value."
  [[ "${BOT_TOKEN}" =~ ^[0-9]{8,}:[A-Za-z0-9_-]{30,}$ ]] || fail "BOT_TOKEN looks malformed."
}

delete_webhook() {
  { set +x; } 2>/dev/null || true
  command -v curl >/dev/null 2>&1 || fail "curl is required."
  command -v jq >/dev/null 2>&1 || fail "jq is required for conservative API response validation."

  local drop_value
  drop_value="false"
  [[ "$DROP_PENDING_UPDATES" -eq 1 ]] && drop_value="true"

  # Not local: the EXIT trap runs after this function has returned, and the
  # curl config holds the token.
  CURL_CONFIG=""
  RESPONSE_FILE=""
  trap 'rm -f "$CURL_CONFIG" "$RESPONSE_FILE"' EXIT
  CURL_CONFIG="$(mktemp)"
  RESPONSE_FILE="$(mktemp)"
  chmod 600 "$CURL_CONFIG" "$RESPONSE_FILE"

  {
    printf 'url = "https://api.telegram.org/bot%s/deleteWebhook"\n' "$BOT_TOKEN"
    printf 'request = "POST"\n'
    printf 'data = "drop_pending_updates=%s"\n' "$drop_value"
    printf 'silent\n'
    printf 'show-error\n'
    printf 'fail\n'
    printf 'max-time = %s\n' "$HTTP_TIMEOUT"
    printf 'output = "%s"\n' "$RESPONSE_FILE"
  } > "$CURL_CONFIG"

  info "Requesting deleteWebhook for long polling. drop_pending_updates=${drop_value}"
  if ! curl --config "$CURL_CONFIG" >/dev/null 2>&1; then
    fail "deleteWebhook failed. Check token, network, and Telegram availability."
  fi

  if jq -e '.ok == true' "$RESPONSE_FILE" >/dev/null 2>&1; then
    pass "Webhook state cleared. Long polling can be used."
  else
    fail "Telegram replied, but deleteWebhook was not confirmed."
  fi
}

main(){
  parse_args "$@"
  validate_common
  load_token
  delete_webhook
}

main "$@"
