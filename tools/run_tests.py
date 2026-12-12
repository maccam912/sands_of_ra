"""Import from a clean checkout, exercise the game, and fail on script errors."""
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT_BIN", "godot")


def check(*args, expected=None):
    print(f"Running {GODOT} --headless {' '.join(args)}", flush=True)
    result = subprocess.run(
        [GODOT, "--headless", *args], cwd=ROOT,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=150,
    )
    output = result.stdout
    failed = (
        result.returncode != 0
        or "ERROR:" in output
        or (expected and expected not in output)
    )
    if failed or "--import" not in args:
        print(output.strip())
    if failed:
        sys.exit(f"Godot failed with arguments {args}")


if __name__ == "__main__":
    check("--import")
    check("--quit-after", "6")
    check("--script", "tests/rules.gd", expected="CHECKS PASSED")
    check("--script", "tests/finale.gd", expected="CHECKS PASSED")
    check("--script", "tests/audio.gd", expected="mute passed")
    check("--script", "tests/profile.gd", expected="CHECKS PASSED")
    check("--script", "tests/sand.gd", expected="CHECKS PASSED")
    check("--script", "tests/game.gd", expected="CHECKS PASSED")
