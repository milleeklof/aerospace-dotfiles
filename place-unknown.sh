#!/bin/bash
# Körs av fångstregeln i aerospace.toml för nya fönster från appar utan egen regel.
# Har appen redan ett fönster öppet hamnar det nya på samma workspace, annars
# flytande på workspace 1.
AS=/opt/homebrew/bin/aerospace # Intel-Mac: /usr/local/bin/aerospace
DEFAULT_WS=1

id=$AEROSPACE_WINDOW_ID
[ -n "$id" ] || exit 1

# Öppnar en app flera fönster samtidigt placeras de ett i taget, i id-ordning.
# Fönster som ännu inte placerats räknas inte som appens "befintliga" fönster.
pending="${TMPDIR:-/tmp}/aerospace-pending"
mkdir -p "$pending"
find "$pending" -type f -mmin +1 -delete
touch "$pending/$id"
trap 'rm -f "$pending/$id"' EXIT

first_pending() { ls "$pending" | sort -n | head -1; }
sleep 0.1 # låter samtidiga fönster hinna registrera sig
for _ in $(seq 1 40); do
  [ "$(first_pending)" = "$id" ] && break
  sleep 0.05
done

# Bundle-id, eller pid för program som saknar ett
windows=$($AS list-windows --all --format '%{window-id}|%{app-bundle-id}|%{app-pid}|%{workspace}|%{window-layout}')
focused_ws=$($AS list-workspaces --focused)

# Helst nuvarande workspace om appen finns där, annars där dess nyaste fönster är.
# Skriver "<workspace> <antal tilade fönster av appen där>".
read -r ws tiled < <(awk -F'|' -v id="$id" -v focused="$focused_ws" -v pending="$(ls "$pending" | tr '\n' ' ')" '
  function app() { return ($2 == "" || $2 == "NULL-APP-BUNDLE-ID") ? "pid:" $3 : $2 }
  BEGIN { n = split(pending, p, " "); for (i = 1; i <= n; i++) skip[p[i]] = 1 }
  $1 == id { mine = app() }
  { line[NR] = $0 }
  END {
    if (mine == "") exit
    for (i = 1; i <= NR; i++) {
      $0 = line[i]
      if ($1 == id || ($1 in skip) || $4 == "" || app() != mine) continue
      if ($5 ~ /tiles|accordion/) tiled[$4]++
      if ($4 == focused) here = 1
      if ($1 + 0 > newest) { newest = $1 + 0; ws = $4 }
    }
    if (here) ws = focused
    if (ws != "") print ws, tiled[ws] + 0
  }' <<<"$windows")

if [ -z "$ws" ]; then
  ws=$DEFAULT_WS
  tiled=0
fi

# Tilat bredvid tilade fönster (dialogrutor behåller AeroSpaces val), annars flytande
[ "$tiled" -gt 0 ] || $AS layout --window-id "$id" floating

# Följ med bara om det nya fönstret har fokus, så att bakgrundsfönster inte stör
follow=()
[ "$($AS list-windows --focused --format '%{window-id}' 2>/dev/null)" = "$id" ] && follow=(--focus-follows-window)
$AS move-node-to-workspace "${follow[@]}" --window-id "$id" "$ws"
