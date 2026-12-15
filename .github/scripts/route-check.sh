#!/bin/sh
# Probes each base URL with a junk token: api.paubox.com answers unrouted paths
# with its own HTML 404 page, so a wrong base fails here without credentials.
#
# With --auth-json each URL must instead answer 401 or 403 with a JSON object,
# because under /v1/email a misspelled path gets an empty 404, not the HTML page.
#
# Usage: route-check.sh [--auth-json] <url> [url ...]
#        <command printing one URL per line> | route-check.sh [--auth-json]
set -eu

mode=marker
if [ "${1:-}" = "--auth-json" ]; then
  mode=auth-json
  shift
fi

MARKER='The resource could not be found'
TOKEN='route-check-not-a-real-key'

urls=$(mktemp)
fails=$(mktemp)
body=$(mktemp)
trap 'rm -f "$urls" "$fails" "$body"' EXIT

if [ "$#" -gt 0 ]; then
  for u in "$@"; do echo "$u"; done > "$urls"
else
  cat > "$urls"
fi

sed 's#/*$##' "$urls" | grep '^https://' | sort -u > "$urls.clean" || true
mv "$urls.clean" "$urls"

if [ ! -s "$urls" ]; then
  echo "route-check: no URLs given" >&2
  exit 1
fi

while IFS= read -r url; do
  if [ "$mode" = auth-json ]; then
    code=$(curl -sS -m 20 -o "$body" -w '%{http_code}' \
             -H "Authorization: Token token=$TOKEN" "$url" || echo 000)
    if { [ "$code" = 401 ] || [ "$code" = 403 ]; } \
         && jq -e 'type == "object"' "$body" > /dev/null 2>&1; then
      echo "ok   $url  ($code)"
    else
      echo "FAIL $url  <- expected a JSON 401 or 403, got $code"
      echo "$url" >> "$fails"
    fi
  elif curl -sS -m 20 -H "Authorization: Token token=$TOKEN" "$url" \
       | grep -qF "$MARKER"; then
    echo "FAIL $url  <- not routed"
    echo "$url" >> "$fails"
  else
    echo "ok   $url"
  fi
done < "$urls"

if [ -s "$fails" ]; then
  echo "See https://docs.paubox.com for the documented base URLs." >&2
  exit 1
fi
