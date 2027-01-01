"""Prueba la app que se reparte en un Android de verdad (emulador), tocando la pantalla como una persona.

Uso: python3 emulador.py app-release.apk carpeta-de-capturas

Comprueba lo que no se puede probar sin Android: que arranca, que los avisos de la sesión y los recordatorios
suenan con la app cerrada, que al volver se retoma la sesión y que una actualización encima no borra nada.
"""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path

APK, OUT = sys.argv[1], Path(sys.argv[2])
PKG = "com.sharifjano.masdermrf"
OUT.mkdir(parents=True, exist_ok=True)


def adb(*args, check=True, binary=False):
    r = subprocess.run(["adb", *args], capture_output=True, timeout=90)
    if check and r.returncode:
        raise SystemExit(f"adb {' '.join(args)}: {r.stderr.decode()}{r.stdout.decode()}")
    return r.stdout if binary else r.stdout.decode(errors="replace")


def shell(cmd, check=True):
    return adb("shell", cmd, check=check)


def shot(name):
    time.sleep(1)
    (OUT / f"{name}.png").write_bytes(adb("exec-out", "screencap", "-p", binary=True))


def screen():
    """Lo que hay en pantalla. Con algo en movimiento Android a veces no responde: se reintenta."""
    for _ in range(8):
        shell("rm -f /sdcard/v.xml; uiautomator dump /sdcard/v.xml", check=False)
        xml = shell("cat /sdcard/v.xml", check=False)
        if xml.startswith("<?xml"):
            return list(ET.fromstring(xml).iter("node"))
        time.sleep(1)
    return []


def find(tag=None, text=None, tries=8, scroll=False):
    for i in range(tries):
        for n in screen():
            if (tag and n.get("resource-id", "").split("/")[-1] == tag) or (text and re.fullmatch(text, n.get("text", ""), re.I)):
                x1, y1, x2, y2 = map(int, re.findall(r"\d+", n.get("bounds")))
                if y2 > y1:
                    return (x1 + x2) // 2, (y1 + y2) // 2
        if scroll:
            w, h = map(int, re.findall(r"(\d+)x(\d+)", shell("wm size"))[-1])
            shell(f"input swipe {w // 2} {h * 6 // 10} {w // 2} {h * 3 // 10} 400")
        time.sleep(1)
    return None


def tap(tag=None, text=None, scroll=False):
    at = find(tag, text, scroll=scroll)
    if not at:
        shot("fallo")
        raise SystemExit(f"No aparece {tag or text}. En pantalla: {[n.get('text') for n in screen() if n.get('text')]}")
    shell(f"input tap {at[0]} {at[1]}")
    time.sleep(1.2)
    print("tocado", tag or text, flush=True)


def keyboard():
    """Espera al teclado: si se escribe mientras se abre, Android 16 repite la primera letra."""
    for _ in range(20):
        if "mInputShown=true" in shell("dumpsys input_method", check=False):
            return time.sleep(2)
        time.sleep(1)
    print("AVISO: el teclado no ha salido", flush=True)


def notifications():
    dump = shell("dumpsys notification --noredact")
    own = [r for r in re.split(r"(?=NotificationRecord\()", dump) if r.startswith("NotificationRecord(") and f"pkg={PKG}" in r[:400]]
    return " | ".join(re.findall(r"android\.title=String \((.*?)\)\n", "\n".join(own)))


def expect_notification(words, seconds):
    end = time.time() + seconds
    while time.time() < end:
        if words in notifications():
            return print("aviso:", words, flush=True)
        time.sleep(2)
    shot("fallo")
    raise SystemExit(f"No ha llegado el aviso «{words}». Hay: {notifications()}\n{shell(f'dumpsys alarm | grep -A3 {PKG} | head -12', check=False)}")


def alarms():
    return len(re.findall(rf"RTC_WAKEUP.*{PKG}", shell("dumpsys alarm")))


def allow():
    """Pregunta de Android por los avisos (desde Android 13)."""
    if int(shell("getprop ro.build.version.sdk")) >= 33:
        at = find("permission_allow_button", tries=5)
        shot("permiso")
        if at:
            shell(f"input tap {at[0]} {at[1]}")
        else:
            print("AVISO: no se ha podido leer la pregunta; se concede a mano", flush=True)
            shell(f"pm grant {PKG} android.permission.POST_NOTIFICATIONS")
        time.sleep(1)


def launch():
    shell(f"am start -W -n {PKG}/.MainActivity")
    time.sleep(2)


def kill():
    """Como cuando Android cierra la app para ahorrar memoria: los avisos tienen que seguir."""
    shell("input keyevent HOME")
    time.sleep(3)
    shell(f"am kill {PKG}")
    time.sleep(1)
    # Android 8 no siempre hace caso a «am kill»: se cierra el proceso directamente.
    if shell(f"pidof {PKG}", check=False).strip():
        shell(f"kill -9 $(pidof {PKG})", check=False)
        time.sleep(1)
    if shell(f"pidof {PKG}", check=False).strip():
        raise SystemExit("No se ha podido cerrar la app")


def ready():
    """Espera a que Android haya arrancado del todo."""
    for _ in range(60):
        if shell("getprop sys.boot_completed", check=False).strip() == "1" and "package:" in shell("pm path android", check=False):
            return time.sleep(8)
        time.sleep(2)
    raise SystemExit("El emulador no arranca")


adb("root", check=False)
time.sleep(3)
adb("wait-for-device")
ready()
# Teléfono en español y en hora de Madrid. El idioma obliga a reiniciar Android por dentro.
shell("setprop persist.sys.locale es-ES; setprop persist.sys.timezone Europe/Madrid; setprop sys.boot_completed 0; stop; start")
ready()
shell("settings put global auto_time 0; input keyevent WAKEUP; wm dismiss-keyguard", check=False)
adb("install", "-r", APK)
adb("logcat", "-c", check=False)

# Bienvenida y primer plan
launch()
tap("onboarding.name")
keyboard()
shell("input text Prueba")
shell("input keyevent BACK")
tap("onboarding.next")
tap("goal.firmness")
for _ in range(4):
    tap("onboarding.next")
tap("onboarding.next")
if not find("today.week"):
    raise SystemExit("No se ha llegado a Hoy")
if not find(text="Hola, Prueba", tries=2):
    raise SystemExit(f"El nombre no coincide: {[n.get('text') for n in screen() if 'Hola' in n.get('text', '')]}")
shot("hoy")

# Recordatorio de la tarde, con la app cerrada
tap("tab.profile")
tap("profile.reminders")
allow()
if not alarms():
    raise SystemExit("No hay recordatorios programados")
today = shell("date +%m%d").strip()
year = shell("date +%Y").strip()
shell(f"date {today}2059{year}.40")
time.sleep(3)
shot("perfil")

# Escribir muy rápido no repite ni pierde letras, y lo escrito se guarda
LETTERS = "abcdefghijklmnopqrstuvwxyz0123456789"
tap("profile.serial", scroll=True)
for _ in range(3):
    shell(f"input text {LETTERS}")
shell("input keyevent BACK")
if not find(text=LETTERS * 3, tries=3):
    shot("fallo")
    raise SystemExit(f"Lo escrito no coincide: {[n.get('text') for n in screen() if 'abc' in n.get('text', '')]}")
kill()
expect_notification("Hoy toca", 60)
shell("cmd statusbar expand-notifications")
shot("recordatorio")
shell("cmd statusbar collapse")
time.sleep(4)  # Hasta que el panel termina de cerrarse, el primer toque se lo queda él

# Sesión: el aviso de los 2 minutos llega con la app cerrada y la cuenta atrás sigue a la vista
launch()
tap("tab.today")
tap("today.start", scroll=True) if find("today.start", tries=2, scroll=True) else tap("today.cool", scroll=True)
tap("session.start")
time.sleep(3)
shot("sesion")
kill()
expect_notification("mitad", 135)
shell("cmd statusbar expand-notifications")
shot("aviso-de-la-sesion")
shell("cmd statusbar collapse")
time.sleep(4)  # Hasta que el panel termina de cerrarse, el primer toque se lo queda él
launch()
tap("today.resume", scroll=True)
time.sleep(1)
shot("sesion-retomada")

# Una versión nueva instalada encima conserva los datos y vuelve a poner los avisos
shell("input keyevent HOME")
adb("install", "-r", APK)
time.sleep(5)
if not alarms():
    raise SystemExit("Al actualizar se han perdido los avisos")
launch()
if not find("today.resume", tries=4, scroll=True) and not find("today.register", tries=2):
    raise SystemExit("Al actualizar se ha perdido la sesión a medias")
shot("tras-actualizar")

crashes = adb("logcat", "-d", "-b", "crash")
if PKG in crashes:
    raise SystemExit(crashes[-4000:])
print("Todo bien")
