"""Smoke test the installed APK on a clean CI emulator. Only synthetic data."""
import pathlib
import re
import subprocess
import time
from xml.etree import ElementTree

out = pathlib.Path("android-proof")
out.mkdir(exist_ok=True)
package = "mx.personal.mosaico"


def adb(*args):
    return subprocess.check_output(["adb", *map(str, args)], timeout=30)


def screen(name):
    (out / (name + ".png")).write_bytes(adb("exec-out", "screencap", "-p"))


def find(label, tap=True):
    for _ in range(6):
        adb("shell", "uiautomator", "dump", "/sdcard/window.xml")
        xml = adb("exec-out", "cat", "/sdcard/window.xml")
        for node in ElementTree.fromstring(xml).iter("node"):
            if label in [node.get("text"), node.get("content-desc"), node.get("class")]:
                if tap:
                    l, t, r, b = map(int, re.findall(r"\d+", node.get("bounds")))
                    adb("shell", "input", "tap", (l+r)//2, (t+b)//2)
                return
        time.sleep(1)
    (out / "window.xml").write_bytes(xml)
    raise AssertionError(label)


def launch():
    adb("shell", "am", "start", "-W", "-n", package + "/.MainActivity")
    time.sleep(2)


try:
    adb("install", "-r", "app-debug.apk")
    launch()
    find("Crear")
    find("Nueva nota")
    find("Texto")
    adb("shell", "input", "text", "MosaicoTest")
    find("MosaicoTest", False)
    screen("note")
    adb("shell", "input", "keyevent", "BACK")
    find("Listo")
    find("Volver")
    find("Crear")
    find("Nuevo lienzo")
    find("Texto")
    find("android.widget.EditText")
    adb("shell", "input", "text", "Canvas")
    find("Listo")
    find("Canvas", False)
    screen("board")
    time.sleep(1)
    adb("shell", "am", "force-stop", package)
    launch()
    find("Nueva nota", False)
    find("Nuevo lienzo", False)
    screen("home")
    find("Configuración")
    find("English")
    find("Dark")
    find("Settings", False)
    time.sleep(1)
    screen("settings")
except Exception:
    screen("failure")
    (out / "log.txt").write_bytes(adb("logcat", "-d", "-b", "crash"))
    raise
