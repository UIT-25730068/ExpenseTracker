#!/usr/bin/env bash
# Creates a demo user and a handful of expenses through the REST API.
#   ./scripts/seed.sh            (backend must be running)
#   BASE_URL=http://192.168.1.10:8080 ./scripts/seed.sh
set -euo pipefail

BASE_URL="${BASE_URL:-http://localhost:8080}"
EMAIL="${EMAIL:-demo@example.com}"
PASSWORD="${PASSWORD:-password123}"

# Predefined category ids (fixed in the shared package: DefaultCategories).
FOOD="00000000-0000-4000-8000-000000000001"
TRANSPORT="00000000-0000-4000-8000-000000000002"
ENTERTAINMENT="00000000-0000-4000-8000-000000000003"
UTILITIES="00000000-0000-4000-8000-000000000004"
SHOPPING="00000000-0000-4000-8000-000000000005"
HEALTH="00000000-0000-4000-8000-000000000006"

iso_days_ago() { date -u -v-"$1"d +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || date -u -d "$1 days ago" +"%Y-%m-%dT%H:%M:%SZ"; }

# Registering twice just returns 409, which is fine.
curl -sS -o /dev/null -X POST "$BASE_URL/auth/register" -H 'Content-Type: application/json' \
  -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}" || true

TOKEN=$(curl -sS -X POST "$BASE_URL/auth/login" -H 'Content-Type: application/json' \
  -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}" | sed -E 's/.*"token":"([^"]+)".*/\1/')
[[ "$TOKEN" == ey* ]] || { echo "Login failed — is the backend running at $BASE_URL?"; exit 1; }

# add <title> <amountVND> <categoryId> <daysAgo> [locationJson] [notes]
add() {
  local title="$1" amount="$2" category="$3" days="$4" location="${5:-null}" notes="${6:-}"
  local notes_json="null"
  [[ -n "$notes" ]] && notes_json="\"$notes\""
  curl -sS -o /dev/null -w "%{http_code}  $title\n" -X POST "$BASE_URL/expenses" \
    -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
    -d "{\"id\":\"$(uuidgen)\",\"title\":\"$title\",\"amount\":$amount,\"date\":\"$(iso_days_ago "$days")\",\"categoryID\":\"$category\",\"location\":$location,\"notes\":$notes_json}"
}

add "Phở bò"            65000  "$FOOD"          0 '{"name":"Phở Hòa Pasteur","latitude":10.7857,"longitude":106.6934}' "Bữa trưa"
add "Cà phê sáng"       35000  "$FOOD"          1 '{"name":"The Coffee House","latitude":10.7769,"longitude":106.7009}'
add "Grab đi làm"       48000  "$TRANSPORT"     1
add "Xăng xe"          120000  "$TRANSPORT"     3
add "Vé xem phim"      180000  "$ENTERTAINMENT" 4 '{"name":"CGV Vincom","latitude":10.7786,"longitude":106.7012}'
add "Tiền điện"        850000  "$UTILITIES"     6 'null' "Tháng này"
add "Áo thun"          320000  "$SHOPPING"      8
add "Khám răng"        450000  "$HEALTH"       12

echo "Done. Sign in with $EMAIL / $PASSWORD"
