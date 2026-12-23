#!/usr/bin/env bash
# Ping réel de la base Supabase pour éviter la pause du forfait gratuit.
# Le secret SUPABASE_URL peut être l'URL du projet ou l'endpoint REST du dashboard.
set -euo pipefail

trim() {
  local value="$1"
  value="${value//$'\r'/}"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "$value"
}

normalize_supabase_url() {
  local url
  url="$(trim "$1")"
  url="${url%/}"
  # Le dashboard expose aussi https://<ref>.supabase.co/rest/v1/
  if [[ "$url" == */rest/v1 ]]; then
    url="${url%/rest/v1}"
  fi
  url="${url%/}"
  printf '%s' "$url"
}

if [[ -z "${SUPABASE_URL:-}" || -z "${SUPABASE_ANON_KEY:-}" ]]; then
  echo "SUPABASE_URL et SUPABASE_ANON_KEY doivent être définis."
  exit 1
fi

BASE_URL="$(normalize_supabase_url "$SUPABASE_URL")"
API_KEY="$(trim "$SUPABASE_ANON_KEY")"
ENDPOINT="${BASE_URL}/rest/v1/keepalive?select=id&limit=1"
HOST="${BASE_URL#https://}"
HOST="${HOST#http://}"

if [[ ! "$BASE_URL" =~ ^https://[^/]+$ ]]; then
  echo "URL Supabase invalide après normalisation : ${BASE_URL}"
  exit 1
fi

echo "Ping de la base sur ${HOST}"

attempt=1
max_attempts=5
body_file="$(mktemp)"
trap 'rm -f "$body_file"' EXIT

while true; do
  http_code="000"
  if http_code="$(
    curl -sS -o "$body_file" -w '%{http_code}' \
      --connect-timeout 20 \
      --max-time 40 \
      -H "apikey: ${API_KEY}" \
      -H "Authorization: Bearer ${API_KEY}" \
      -H "Accept: application/json" \
      "$ENDPOINT"
  )"; then
    :
  else
    http_code="${http_code:-000}"
  fi

  body="$(cat "$body_file" 2>/dev/null || true)"

  if [[ "$http_code" == "200" && "$body" == \[* ]]; then
    echo "Base active (HTTP ${http_code})."
    exit 0
  fi

  echo "Tentative ${attempt}/${max_attempts} échouée (HTTP ${http_code})."
  if [[ -n "$body" ]]; then
    echo "$body"
  fi

  # 4xx hors timeout/rate-limit : réessayer ne changera pas la réponse.
  if [[ "$http_code" =~ ^4[0-9][0-9]$ && "$http_code" != "408" && "$http_code" != "429" ]]; then
    echo "La requête a atteint Supabase, mais la lecture de keepalive a été refusée."
    echo "Vérifiez SUPABASE_URL, SUPABASE_ANON_KEY et les droits de lecture sur la table keepalive."
    exit 1
  fi

  if (( attempt >= max_attempts )); then
    echo "Le ping n'a pas lu la table keepalive."
    echo "Si le projet est en pause, restaurez-le dans le dashboard Supabase, puis relancez ce workflow."
    exit 1
  fi

  sleep $((attempt * 4))
  attempt=$((attempt + 1))
done