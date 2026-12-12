"""Render missing dry foley for Sands of Ra. Requires Python, numpy and ffmpeg.

Set ELEVENLABS_API_KEY, or set ELEVENLABS_KEY_FILE to an owner-only key file
outside the project. Run python3 tools/generate_audio.py [optional names...].
This spends ElevenLabs credits only for missing recordings. The APK and CI
use the checked-in WAVs and never need a key.

The shipped pluck and drum are tuned to 294 Hz and 126 Hz respectively.
If replacing those samples, verify pitch before reusing the in-game mix.
"""
import argparse
import json
import os
from pathlib import Path
import stat
import subprocess
import urllib.request
import wave

import numpy as np

DEST = Path(__file__).resolve().parents[1] / "assets/audio"
ENDPOINT = "https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_128"
RATE = 32000
# Duration requested, maximum playback time, prompt.
SOUNDS = {
    "stone": (0.5, 0.19, "A single small polished gemstone placed gently down on a smooth marble surface. One satisfying crisp rounded clack. Close dry foley."),
    "sand": (0.5, 0.28, "A quick delicate swipe through fine sand, silky grains sliding away with one short airy swish. Soft, close and dry."),
    "drop": (0.5, 0.23, "A single water droplet falls into a small bowl, soft round plop with a juicy upward pitch bend. Clean intimate studio foley, very short."),
    "drum": (0.8, 0.65, "One gentle deep doum tap at the center of an Egyptian clay darbuka drum with a bare hand. A warm low hollow thump, short natural resonance. Only one hit, isolated."),
    "pluck": (1.1, 1.08, "Single warm nylon harp string plucked gently once, a clear resonant midrange D4 note. Mellow, round woody attack with a clean natural decay. Isolated single note sample, no melody."),
    "bloom": (1.35, 1.35, "A soft magical gust of golden sand blooms into a sparkling trail of very delicate metallic shimmering grains. Gentle airy rise and fade away. A single enchanted sound effect, no music."),
}


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def key():
    if os.getenv("ELEVENLABS_API_KEY"):
        return os.environ["ELEVENLABS_API_KEY"]
    if not os.getenv("ELEVENLABS_KEY_FILE"):
        raise SystemExit("Set ELEVENLABS_API_KEY or ELEVENLABS_KEY_FILE first")
    path = Path(os.environ["ELEVENLABS_KEY_FILE"])
    meta = path.stat()
    if not stat.S_ISREG(meta.st_mode) or meta.st_uid != os.getuid() or meta.st_mode & 0o077:
        raise PermissionError("Use an owner-only key file")
    return path.read_text().strip()


def render(name):
    seconds, duration, prompt = SOUNDS[name]
    payload = dict(text=prompt, duration_seconds=seconds, prompt_influence=0.65,
                   model_id="eleven_text_to_sound_v2", loop=False)
    request = urllib.request.Request(ENDPOINT, data=json.dumps(payload).encode(),
        headers={"xi-api-key": key(), "Content-Type": "application/json", "Accept": "audio/mpeg"})
    with urllib.request.build_opener(NoRedirect()).open(request, timeout=120) as reply:
        mp3 = reply.read()
    # Keep single taps small and responsive, including on low-end phones.
    signal = subprocess.run(["ffmpeg", "-loglevel", "error", "-f", "mp3", "-i", "-",
        "-af", "highpass=f=65,lowpass=f=9400", "-ar", str(RATE), "-ac", "1",
        "-f", "f32le", "-"], input=mp3, stdout=subprocess.PIPE, check=True).stdout
    x = np.frombuffer(signal, dtype="<f4").astype(float)
    active = np.flatnonzero(np.abs(x) > np.max(np.abs(x)) * 0.02)
    start = max(0, active[0] - RATE // 500)
    end = min(start + round(RATE * duration), active[-1] + RATE // 20)
    x = x[start:end]
    x[:32] *= np.linspace(0, 1, 32)
    fade = min(len(x) // 3, RATE // 7)
    x[-fade:] *= np.cos(np.linspace(0, np.pi / 2, fade)) ** 2
    # Match the loudest 25 ms across effects and retain headroom for transients.
    width = RATE // 40
    energy = np.cumsum(x * x)
    rms = np.sqrt(np.max(energy[width:] - energy[:-width]) / width)
    x *= min(0.21 / rms, 0.8 / np.max(np.abs(x)))
    temporary = DEST / (name + ".part")
    with wave.open(str(temporary), "wb") as wav:
        wav.setparams((1, 2, RATE, 0, "NONE", ""))
        wav.writeframes(np.round(x * 32767).astype("<i2").tobytes())
    temporary.replace(DEST / (name + ".wav"))
    print(f"Created {name} ({len(x) / RATE:.2f}s)", flush=True)


def click():
    # Isolate just the first contact of a stone for picking up a single tile.
    with wave.open(str(DEST / "stone.wav"), "rb") as src:
        data = src.readframes(RATE * 40 // 1000)
    samples = np.frombuffer(data, dtype="<i2").copy()
    samples[-160:] = samples[-160:] * np.arange(159, -1, -1) / 160
    with wave.open(str(DEST / "click.wav"), "wb") as dst:
        dst.setparams((1, 2, RATE, 0, "NONE", ""))
        dst.writeframes(samples.tobytes())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("names", nargs="*")
    names = parser.parse_args().names or SOUNDS
    DEST.mkdir(exist_ok=True, parents=True)
    if set(names) - SOUNDS.keys():
        parser.error("valid recordings are " + ", ".join(SOUNDS))
    for name in names:
        if not (DEST / (name + ".wav")).exists():
            render(name)
        if name == "stone":
            click()
