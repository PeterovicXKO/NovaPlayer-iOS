#!/usr/bin/env bash
# Automatischer Durchlauf im iPhone-Simulator (läuft im GitHub-Workflow).
# Startet die App mit einem nachgebauten Anbieter, öffnet nacheinander alle Bildschirme,
# prüft Laden und Wiedergabe und macht Bildschirmfotos.
set -u

APP="$1"
UDID="$2"
OUT=ci-out
BUNDLE=com.nova.player.ios
SERVER=http://127.0.0.1:8899
mkdir -p "$OUT/shots"
: > "$OUT/report.txt"

FAIL=0
N=0
note() { echo "$*" | tee -a "$OUT/report.txt"; }
fail() { FAIL=$((FAIL + 1)); note "FEHLER: $*"; }

python3 ci/mock_server.py ci/media 8899 > "$OUT/mock.log" 2>&1 &
MOCK=$!
sleep 2
curl -sf -o /dev/null "$SERVER/small.m3u" || fail "Test-Server läuft nicht"

xcrun simctl boot "$UDID" > /dev/null 2>&1 || true
xcrun simctl bootstatus "$UDID" -b > /dev/null 2>&1 || true
xcrun simctl install "$UDID" "$APP" || fail "Installation im Simulator fehlgeschlagen"
DATA=$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data 2>/dev/null)
STATUS="$DATA/Documents/status.json"
note "Simulator: $(xcrun simctl list devices | grep "$UDID" | sed 's/ (.*//' | xargs)"

launch() { # weitere Startparameter …
  xcrun simctl terminate "$UDID" "$BUNDLE" > /dev/null 2>&1 || true
  rm -f "$STATUS"
  xcrun simctl launch "$UDID" "$BUNDLE" "$@" > /dev/null 2>&1 || fail "App-Start fehlgeschlagen ($*)"
}
status() { # Python-Ausdruck über d
  python3 -c "
import json, sys
try:
    d = json.load(open(sys.argv[1]))
    print(eval(sys.argv[2]))
except Exception:
    print('')
" "$STATUS" "$1"
}
wait_status() { # ausdruck timeout_s
  local t=0
  while [ "$t" -lt "$2" ]; do
    [ "$(status "$1")" = "True" ] && return 0
    sleep 1
    t=$((t + 1))
  done
  return 1
}
shot() {
  N=$((N + 1))
  local f
  f=$(printf "%s/shots/%02d_%s" "$OUT" "$N" "$1")
  xcrun simctl io "$UDID" screenshot "$f.png" > /dev/null 2>&1
  sips -s format jpeg -s formatOptions 70 -Z 1200 "$f.png" --out "$f.jpg" > /dev/null 2>&1 && rm -f "$f.png"
}
running() { xcrun simctl spawn "$UDID" launchctl list 2>/dev/null | grep -q "$BUNDLE"; }

XT="d['live']==4000 and d['movie']==25000 and d['series']==3000"
PLAYING="d['player'].get('ready',0)>=1 and d['player'].get('position',0)>3"

# ------------------------------------------------------------ 1. Erster Start ohne Playlist
launch
sleep 6
running || fail "App läuft nach dem ersten Start nicht"
shot erster_start

# ------------------------------------------------------------ 2. Xtream: Listen laden (4.000 Sender, 25.000 Filme, 3.000 Serien)
T0=$(date +%s)
launch -demoServer "$SERVER" -screen live
wait_status "$XT" 150 || fail "Xtream-Katalog nicht vollständig geladen: $(status "(d['live'],d['movie'],d['series'],d['errors'])")"
note "Xtream-Katalog geladen in $(( $(date +%s) - T0 )) s (inkl. App-Start): $(status "(d['live'],d['movie'],d['series'])")"
sleep 4
shot live
launch -demoServer "$SERVER" -screen movies
T0=$(date +%s)
wait_status "$XT" 60 || fail "Zweiter Start: Listen kamen nicht aus dem Zwischenspeicher"
note "Zweiter Start, Listen aus dem Zwischenspeicher: $(( $(date +%s) - T0 )) s"
sleep 5
shot filme
launch -demoServer "$SERVER" -screen series
wait_status "$XT" 60 || fail "Serien nicht geladen"
sleep 5
shot serien
launch -demoServer "$SERVER" -screen detail
wait_status "$XT" 60 || fail "Detailseite: Listen nicht geladen"
sleep 5
shot film_detail
launch -demoServer "$SERVER" -screen seriesdetail
wait_status "$XT" 60 || fail "Seriendetail: Listen nicht geladen"
sleep 6
shot serie_detail
launch -demoServer "$SERVER" -screen settings
wait_status "$XT" 60 || true
sleep 3
shot einstellungen

# ------------------------------------------------------------ 3. Wiedergabe
launch -demoServer "$SERVER" -screen player -liveFormat ts
wait_status "$PLAYING" 90 || fail "Live (MPEG-TS) spielt nicht: $(status "d['player']")"
note "Live MPEG-TS: $(status "(d['player'].get('title'), round(d['player'].get('position',0),1))")"
shot live_ts
launch -demoServer "$SERVER" -screen player -liveFormat ts -keepControls YES
wait_status "$PLAYING" 90 || fail "Live mit Bedienung spielt nicht"
shot live_ts_bedienung

launch -demoServer "$SERVER" -screen player -liveFormat m3u8
wait_status "$PLAYING" 90 || fail "Live (HLS) spielt nicht: $(status "d['player']")"
note "Live HLS: $(status "(d['player'].get('title'), round(d['player'].get('position',0),1))")"
shot live_hls

launch -demoServer "$SERVER" -screen movieplayer -liveFormat ts
wait_status "d['player'].get('ready',0)>=1 and d['player'].get('position',0)>14" 120 || fail "Film spielt nicht: $(status "d['player']")"
note "Film: $(status "(d['player'].get('title'), round(d['player'].get('position',0),1), round(d['player'].get('duration',0),1), d['player'].get('audioTracks'), d['player'].get('subtitleTracks'))")"
[ "$(status "d['player'].get('audioTracks',0)>=2")" = "True" ] || fail "Tonspuren des Films wurden nicht erkannt"
[ "$(status "d['player'].get('subtitleTracks',0)>=1")" = "True" ] || fail "Untertitel des Films wurden nicht erkannt"
shot film_laeuft
launch -demoServer "$SERVER" -screen movieplayer -liveFormat ts -keepControls YES
wait_status "d['player'].get('ready',0)>=1 and d['player'].get('position',0)>20" 120 || fail "Film mit Bedienung spielt nicht: $(status "d['player']")"
shot film_bedienung
sleep 2

# App mitten im Film beenden – die Stelle muss trotzdem gemerkt sein
launch -demoServer "$SERVER" -screen detail
wait_status "$XT" 60 || true
[ "$(status "d['resume']>=1")" = "True" ] || fail "Wiedergabeposition wurde nicht gespeichert"
sleep 4
shot film_fortsetzen

# ------------------------------------------------------------ 4. Große M3U (60.000 Einträge)
T0=$(date +%s)
launch -demoM3U "$SERVER/big.m3u" -screen live
wait_status "d['live']==30000 and d['movie']==25000 and d['series']==5000" 240 || fail "Große M3U nicht vollständig geladen: $(status "(d['live'],d['movie'],d['series'],d['errors'])")"
note "M3U mit 60.000 Einträgen geladen in $(( $(date +%s) - T0 )) s (inkl. App-Start)"
sleep 4
shot m3u_live
launch -demoM3U "$SERVER/big.m3u" -screen player
wait_status "$PLAYING" 120 || fail "M3U-Sender spielt nicht: $(status "d['player']")"
shot m3u_player
launch -demoM3U "$SERVER/big.m3u" -screen movies
sleep 8
shot m3u_filme
running || fail "App läuft am Ende des Tests nicht mehr"

# ------------------------------------------------------------ Auswertung
xcrun simctl terminate "$UDID" "$BUNDLE" > /dev/null 2>&1 || true
xcrun simctl spawn "$UDID" log show --last 20m --style compact --predicate 'process == "NovaPlayer"' 2>/dev/null | tail -400 > "$OUT/app.log" || true
CRASHES=$(ls ~/Library/Logs/DiagnosticReports/ 2>/dev/null | grep -c "NovaPlayer" || true)
if [ "${CRASHES:-0}" -gt 0 ]; then
  fail "$CRASHES Absturzbericht(e) gefunden"
  for f in ~/Library/Logs/DiagnosticReports/NovaPlayer*; do head -c 20000 "$f" > "$OUT/crash_$(basename "$f").txt"; done
fi
kill "$MOCK" 2>/dev/null || true

if [ "$FAIL" -gt 0 ]; then
  note "ERGEBNIS: $FAIL Problem(e) gefunden"
  exit 1
fi
note "ERGEBNIS: alle Prüfungen bestanden"
