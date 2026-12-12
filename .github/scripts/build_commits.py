"""Test each revision, then sign and verify only those that passed."""
import json
import os
import re
import subprocess
import sys
from hashlib import sha256
from pathlib import Path


def stamp(checkout, code, version):
    for path, key, value in (
        ("export_presets.cfg", "version/code", str(code)),
        ("export_presets.cfg", "version/name", f'"{version}"'),
        ("project.godot", "config/version", f'"{version}"'),
    ):
        file = checkout / path
        text, count = re.subn(f"(?m)^{key}=.*$", f"{key}={value}", file.read_text())
        if count != 1:
            raise ValueError(f"Expected exactly one {key} in {path}")
        file.write_text(text)


def test(checkout, code, version):
    checkout.mkdir()
    archive = checkout.with_suffix(".tar")
    subprocess.run(["git", "archive", "--output", archive, checkout.name], check=True)
    subprocess.run(["tar", "-xf", archive, "-C", checkout], check=True)
    archive.unlink()
    stamp(checkout, code, version)
    subprocess.run([sys.executable, "tools/run_tests.py"], cwd=checkout, check=True)


def package(checkout, output, code, version):
    apk = checkout.parent / "SandsOfRa.apk"
    apk.unlink(missing_ok=True)
    subprocess.run([os.environ["GODOT_BIN"], "--headless", "--export-release", "Android", apk],
                   cwd=checkout, check=True)
    tools = Path(os.environ["ANDROID_HOME"]) / "build-tools" / "36.0.0"
    subprocess.run([tools / "apksigner", "verify", "--verbose", apk], check=True)
    badging = subprocess.check_output([tools / "aapt", "dump", "badging", apk], text=True)
    expected = f"package: name='dev.maccam912.sandsofra' versionCode='{code}' versionName='{version}'"
    if expected not in badging:
        raise ValueError(f"Missing APK identity {expected}")
    if "application-debuggable" in badging or "android.permission.INTERNET" in badging:
        raise ValueError("Release APK must be offline and non-debuggable")
    digest = sha256(apk.read_bytes()).hexdigest()
    output.mkdir(parents=True)
    apk.rename(output / apk.name)
    (output / "VERSION").write_text(f"{version}\n{code}\n{checkout.name}\n")
    (output / "SHA256SUMS.txt").write_text(f"{digest}  {apk.name}\n")


def main(phase):
    staging = Path(os.environ["RUNNER_TEMP"]) / "commit-builds"
    staging.mkdir(exist_ok=True)
    failed = False
    for commit in json.loads(os.environ["COMMIT_BATCH"]):
        sha, code = commit["sha"], commit["code"]
        version = f"0.1.{code}"
        checkout = staging / sha
        passed = staging / f"{sha}.passed"
        print(f"::group::{phase} {sha}", flush=True)
        try:
            if phase == "test":
                test(checkout, code, version)
                passed.touch()
            elif phase == "export" and passed.exists():
                package(checkout, Path("build/ci-releases") / sha, code, version)
        except (OSError, ValueError, subprocess.SubprocessError) as error:
            print(f"::error::{phase} failed for {sha}: {error}", flush=True)
            failed = True
        finally:
            print("::endgroup::", flush=True)
    return int(failed)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
