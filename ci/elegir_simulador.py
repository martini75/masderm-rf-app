#!/usr/bin/env python3
"""Imprime el UDID del iPhone del simulador para las pruebas: iOS más reciente, iPhone 17 si está.

    xcrun simctl list devices available -j | python3 ci/elegir_simulador.py
"""
import json
import re
import sys

simuladores = []
for sistema, moviles in json.load(sys.stdin)["devices"].items():
    # Solo «iOS-27-2»: el iPhone plegable tiene su propio iOS, con un nombre más largo.
    version = re.search(r"\.iOS-(\d+(?:-\d+)*)$", sistema)
    if version:
        numeros = [int(n) for n in version[1].split("-")]
        simuladores += [(numeros, m["name"] == "iPhone 17", m["udid"]) for m in moviles if "iPhone" in m["name"]]
if not simuladores:
    sys.exit("::error::No hay ningún simulador de iPhone en este Mac")
print(max(simuladores)[2])
