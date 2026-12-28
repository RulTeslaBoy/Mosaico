"""Select the latest installed stable Xcode 26 without changing system settings."""
import os
from pathlib import Path
import re
import subprocess


def choose(candidates):
    versions = []
    for path, output in candidates:
        match = re.match(r"Xcode (26(?:\.\d+)*)(?:\n|$)", output)
        if match and "beta" not in str(path).lower():
            versions.append((tuple(map(int, match[1].split("."))), str(path)))
    if not versions:
        raise RuntimeError("No se encontró una instalación estable de Xcode 26")
    return max(versions)[1]


def installed():
    for app in sorted(Path("/Applications").glob("Xcode*.app")):
        developer = app / "Contents/Developer"
        result = subprocess.run(["xcodebuild", "-version"], text=True,
                                env=dict(os.environ, DEVELOPER_DIR=str(developer)),
                                capture_output=True)
        if result.returncode == 0:
            yield developer, result.stdout


if __name__ == "__main__":
    print("DEVELOPER_DIR=" + choose(installed()))
