#!/bin/bash
# Prueba abrir la app tocando un recordatorio (OpenFromReminderUITests).
#
#   ci/pruebas_avisos.sh <udid del simulador>
#
# Necesita la app y las pruebas ya compiladas en build/ui. El simulador recibe cada pocos
# segundos un aviso como los recordatorios de la app, y las pruebas tocan el primero que ven.
set -eo pipefail
UDID="$1"
APP_ID=$(plutil -extract CFBundleIdentifier raw build/ui/Build/Products/Debug-iphonesimulator/MasdermRF.app/Info.plist)
# Al desinstalar se vuelve a preguntar por el permiso de avisos.
xcrun simctl uninstall "$UDID" "$APP_ID"

cat > build/recordatorio.json <<'JSON'
{"aps": {"alert": {"title": "Recordatorio de prueba", "body": "Toca para abrir la app"}, "category": "session-reminder"}}
JSON
# Falla mientras la app no está instalada: da igual, se sigue intentando.
while true; do xcrun simctl push "$UDID" "$APP_ID" build/recordatorio.json >/dev/null 2>&1 || true; sleep 8; done &
AVISOS=$!
trap 'kill $AVISOS' EXIT

xcodebuild test-without-building \
  -project MasdermRF.xcodeproj \
  -scheme MasdermRF \
  -destination "id=$UDID" \
  -only-testing:MasdermRFUITests/OpenFromReminderUITests \
  -derivedDataPath build/ui \
  | tee build/ui-abrir-aviso.log | grep -E "error:|Test Case|TEST|\*\*"
