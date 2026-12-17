"""Escribe lo que lee la app para actualizarse sola (rama «actualizaciones»).

  python3 ci/feed.py contenido <carpeta_de_contenido> <carpeta_feed> <commit>
      Valida cada JSON, lo copia a <feed>/contenido/ y escribe contenido/manifest.json con su
      huella SHA-256. Si un JSON está roto, falla y no se publica nada.

  python3 ci/feed.py release <carpeta_feed> <version> <build> <url> [nota]
      Escribe <feed>/release.json: la última compilación disponible en TestFlight.
"""
import datetime, hashlib, json, pathlib, shutil, sys

# Los nombres que la app sabe leer (UpdateCenter.validators). Los demás no se publican.
CONOCIDOS = {"tutorial", "products", "brand"}


def ahora():
    return datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def contenido(origen, feed, commit):
    origen, destino = pathlib.Path(origen), pathlib.Path(feed) / "contenido"
    if destino.exists():
        shutil.rmtree(destino)
    destino.mkdir(parents=True)
    huellas = {}
    for f in sorted(origen.glob("*.json")):
        if f.stem not in CONOCIDOS:
            continue
        datos = f.read_bytes()
        json.loads(datos)  # Un JSON roto para la publicación aquí, no en los iPhone.
        (destino / f.name).write_bytes(datos)
        huellas[f.stem] = hashlib.sha256(datos).hexdigest()
    if not huellas:
        sys.exit(f"No hay contenido que publicar en {origen}")
    manifiesto = {"publishedAt": ahora(), "commit": commit, "files": huellas}
    (destino / "manifest.json").write_text(json.dumps(manifiesto, indent=2, sort_keys=True) + "\n")
    print(json.dumps(manifiesto, indent=2, sort_keys=True))


def release(feed, version, build, url, nota=None):
    datos = {"version": version, "build": int(build), "url": url, "publishedAt": ahora()}
    if nota:
        datos["notes"] = nota
    pathlib.Path(feed).mkdir(parents=True, exist_ok=True)
    (pathlib.Path(feed) / "release.json").write_text(json.dumps(datos, indent=2, sort_keys=True) + "\n")
    print(json.dumps(datos, indent=2, sort_keys=True))


if __name__ == "__main__":
    orden, *args = sys.argv[1:]
    {"contenido": contenido, "release": release}[orden](*args)
