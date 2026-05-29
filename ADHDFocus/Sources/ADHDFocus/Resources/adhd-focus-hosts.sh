#!/bin/sh
set -eu

HOSTS_FILE="/etc/hosts"
BEGIN_MARKER="# >>> ADHD Focus block"
END_MARKER="# <<< ADHD Focus block"
MODE="${1:-}"
DOMAINS_FILE="${2:-}"

if [ "$MODE" != "apply" ] && [ "$MODE" != "clear" ]; then
  echo "usage: adhd-focus-hosts.sh apply <domains-file> | clear" >&2
  exit 64
fi

TMP_FILE="$(mktemp)"
cleanup() {
  rm -f "$TMP_FILE"
}
trap cleanup EXIT

awk -v begin="$BEGIN_MARKER" -v end="$END_MARKER" '
  $0 == begin { skipping = 1; next }
  $0 == end { skipping = 0; next }
  skipping != 1 { print }
' "$HOSTS_FILE" > "$TMP_FILE"

if [ "$MODE" = "apply" ]; then
  if [ ! -f "$DOMAINS_FILE" ]; then
    echo "domains file not found: $DOMAINS_FILE" >&2
    exit 66
  fi

  {
    printf "\n%s\n" "$BEGIN_MARKER"
    while IFS= read -r domain || [ -n "$domain" ]; do
      domain="$(printf "%s" "$domain" | tr '[:upper:]' '[:lower:]' | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
      case "$domain" in
        ""|\#*) continue ;;
      esac
      printf "0.0.0.0 %s\n" "$domain"
      printf "::1 %s\n" "$domain"
    done < "$DOMAINS_FILE"
    printf "%s\n" "$END_MARKER"
  } >> "$TMP_FILE"
fi

cp "$TMP_FILE" "$HOSTS_FILE"
/usr/bin/dscacheutil -flushcache >/dev/null 2>&1 || true
/usr/bin/killall -HUP mDNSResponder >/dev/null 2>&1 || true
