#!/usr/bin/env bash
# Falla si la app firmada no lleva todos los permisos de App/MasdermRF.entitlements.
#
#   ci/comprobar_permisos.sh <ruta.app>
set -euo pipefail
FIRMADOS="$(mktemp)"
codesign -d --entitlements - --xml "$1" > "$FIRMADOS" 2>/dev/null
python3 - App/MasdermRF.entitlements "$FIRMADOS" <<'PY'
import plistlib, sys
pedidos, firmados = (plistlib.load(open(ruta, "rb")) for ruta in sys.argv[1:])
faltan = [clave for clave, valor in pedidos.items() if firmados.get(clave) != valor]
if faltan:
    sys.exit(f"::error::La app firmada no lleva estos permisos: {', '.join(faltan)}")
print(f"Permisos de la app en la firma: {', '.join(pedidos)}")
PY
