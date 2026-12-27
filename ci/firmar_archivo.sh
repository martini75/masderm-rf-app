#!/usr/bin/env bash
# Pone los permisos (entitlements) de la app en un .xcarchive compilado sin firmar.
#
#   ci/firmar_archivo.sh <ruta.xcarchive>
#
# Firmar al compilar obliga a cada Mac nuevo de GitHub a crear un certificado «Apple
# Development» en la cuenta. Por eso se compila sin firmar y aquí se hace una firma local
# («ad hoc»), que no usa ningún certificado y solo sirve para dejar escritos los permisos.
# La exportación los lee y firma de verdad con el certificado de distribución de Apple.
set -euo pipefail
APP="$1/Products/Applications/MasdermRF.app"
PERMISOS="App/MasdermRF.entitlements"

# De dentro afuera: firmar la app sella lo que contiene.
EXTENSIONES=()
for ext in "$APP"/PlugIns/*.appex; do
  # Si se añade otra extensión, o esta pasa a tener permisos, hay que firmarla aquí con los suyos.
  if [ "$(basename "$ext")" != "MasdermRFWidgets.appex" ]; then
    echo "::error::Extensión sin preparar en ci/firmar_archivo.sh: $(basename "$ext")"; exit 1
  fi
  EXTENSIONES+=("$ext")
done
if [ -d "$APP/Frameworks" ]; then
  echo "::error::La app lleva Frameworks: hay que firmarlos en ci/firmar_archivo.sh"; exit 1
fi
codesign --force --sign - --generate-entitlement-der "${EXTENSIONES[@]}"
codesign --force --sign - --generate-entitlement-der --entitlements "$PERMISOS" "$APP"
codesign --verify --deep --strict "$APP"
ci/comprobar_permisos.sh "$APP"
