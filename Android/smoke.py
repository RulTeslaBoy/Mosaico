"""Smoke test the installed APK on a clean CI emulator. Only synthetic data."""
import pathlib
import base64
import hashlib
import json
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
    adb("shell","settings","put","global","animator_duration_scale","1")
    video=subprocess.Popen(["adb","shell","screenrecord","--size","540x1200","--time-limit","9","/sdcard/motion.mp4"])
    time.sleep(.7)
    launch()
    find("Crear")
    find("Nueva nota")
    find("Texto")
    adb("shell", "input", "text", "MosaicoTest")
    find("MosaicoTest", False)
    screen("note")
    if video.wait(timeout=16)==0:
        adb("pull","/sdcard/motion.mp4",out/"motion.mp4")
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
    find("Búsqueda avanzada")
    find("Restablecer filtros", False)
    screen("filters")
    find("Últimos 7 días")
    find("Listo")
    find("Configuración")
    find("English")
    find("Dark")
    find("Settings", False)
    time.sleep(1)
    screen("settings")

    # A second isolated test on this clean ephemeral emulator only.
    adb("shell", "am", "force-stop", package)
    def write_private(name, data):
        subprocess.run(["adb","shell","-T","run-as "+package+" sh -c 'cat > files/"+name+"'"],
                       input=data,check=True,timeout=30)
    def asset(name):
        data=base64.b64decode((pathlib.Path("Android/fixtures")/(name+".b64")).read_bytes())
        digest=hashlib.sha256(data).hexdigest()
        write_private("assets/"+digest,data)
        return dict(kind="file", text=name, asset=digest, mime="image/"+name.split(".")[1])
    board=dict(kind="board",title="Estudio",items=[
        dict(**asset("star.png"),w=240,h=126,y=-65),
        dict(**asset("test.gif"),w=120,h=80,y=90)])
    write_private("library-v1.json",json.dumps(dict(docs=[board])).encode())
    launch()
    find("Estudio")
    find("star.png")
    time.sleep(.5)
    screen("alpha")
    find("Fotogramas")
    find("Fotograma siguiente")
    find("150 ms",False)
    time.sleep(.4)
    screen("analyzer")
except Exception:
    screen("failure")
    (out / "log.txt").write_bytes(adb("logcat", "-d", "-b", "crash"))
    raise
