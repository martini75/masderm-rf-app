"""Resume los informes de fallo (.ips) de la app en el simulador: motivo y hilo que falló.

  python3 ci/motivo_cierre.py ~/Library/Logs/DiagnosticReports/MasdermRF*.ips
"""
import json, sys

for path in sys.argv[1:]:
    with open(path) as f:
        f.readline()  # La primera línea es una cabecera aparte.
        report = json.load(f)
    images = report.get("usedImages", [])

    def show(frames):
        for frame in frames[:25]:
            print("   ", images[frame["imageIndex"]].get("name", "?"), frame.get("symbol", "?"))

    print("==", path.rsplit("/", 1)[-1])
    print("Excepción:", report.get("exception"))
    print("Motivo:", report.get("asi"), report.get("exceptionReason"))
    if report.get("lastExceptionBacktrace"):
        print("  Dónde saltó la excepción:")
        show(report["lastExceptionBacktrace"])
    for i, thread in enumerate(report.get("threads", [])):
        if thread.get("triggered"):
            print(f"  Hilo {i} (cola {thread.get('queue')}):")
            show(thread["frames"])
