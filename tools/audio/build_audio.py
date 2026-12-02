#!/usr/bin/env python3
"""Synthesise every sound Horde Survival plays, from code.

The project owns its audio: no files are downloaded and nothing is licensed.
Running this script rebuilds `game/audio/sfx/*.wav` and the looping
`game/audio/music/ambient_bed.ogg`. It is deterministic: the same numpy version
produces the same bytes, so a regenerated asset is either identical or an
intentional edit.

    python tools/audio/build_audio.py            # rebuild everything
    python tools/audio/build_audio.py --sfx-only # skip the 2:24 bed
    python tools/audio/build_audio.py --check    # report what is missing

Requires numpy (the bundled DSH python has it) and ffmpeg on PATH for the ogg
encode. WAVs are 16-bit mono at 44.1 kHz; the bed is 16-bit stereo.
"""

from __future__ import annotations

import argparse
import math
import os
import shutil
import subprocess
import sys
import tempfile
import wave

import numpy as np

SR = 44100
TAU = 2.0 * math.pi
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SFX_DIR = os.path.join(ROOT, "game", "audio", "sfx")
MUSIC_DIR = os.path.join(ROOT, "game", "audio", "music")
MUSIC_NAME = "ambient_bed"
MUSIC_SECONDS = 144.0
MUSIC_CROSSFADE = 2.0


# --------------------------------------------------------------------------
# oscillators and envelopes
# --------------------------------------------------------------------------


def timeline(duration: float) -> np.ndarray:
    return np.arange(int(round(duration * SR)), dtype=np.float64) / SR



def sweep(start: float, end: float, duration: float, exp: bool = True) -> np.ndarray:
    n = int(round(duration * SR))
    if n <= 0:
        return np.zeros(0)
    if exp and start > 0.0 and end > 0.0:
        curve = start * (end / start) ** (np.arange(n) / max(1, n - 1))
    else:
        curve = np.linspace(start, end, n)
    return TAU * np.cumsum(curve) / SR


def sine(freq, duration: float = None, phase: float = 0.0) -> np.ndarray:
    if np.ndim(freq) == 0:
        t = timeline(duration)
        return np.sin(TAU * float(freq) * t + phase)
    return np.sin(np.asarray(freq) + phase)


def harmonics(freq: float, duration: float, count: int, tilt: float = 1.0) -> np.ndarray:
    """A band-limited saw/triangle-ish tone: `count` partials, descending power."""
    t = timeline(duration)
    out = np.zeros_like(t)
    for k in range(1, count + 1):
        out += np.sin(TAU * freq * k * t) / (k ** tilt)
    return out / max(1e-9, np.max(np.abs(out)))


def env_ad(duration: float, attack: float, decay: float, curve: float = 2.0) -> np.ndarray:
    """Attack then exponential decay to zero at `duration`."""
    t = timeline(duration)
    out = np.zeros_like(t)
    attack = max(1e-4, attack)
    attack_n = min(len(t), int(round(attack * SR)))
    out[:attack_n] = np.linspace(0.0, 1.0, attack_n)
    rest = len(t) - attack_n
    if rest > 0:
        span = max(1e-4, duration - attack)
        out[attack_n:] = np.exp(-curve * np.linspace(0.0, 1.0, rest) * (span / max(1e-4, decay)))
    return out


def env_adsr(duration: float, attack: float, release: float) -> np.ndarray:
    t = timeline(duration)
    out = np.ones_like(t)
    a = min(len(t), int(round(attack * SR)))
    if a > 0:
        out[:a] = np.linspace(0.0, 1.0, a)
    r = min(len(t), int(round(release * SR)))
    if r > 0:
        out[-r:] *= np.linspace(1.0, 0.0, r)
    return out


def swell(duration: float, peak_at: float, exponent: float = 2.0) -> np.ndarray:
    """Rises to 1.0 at `peak_at` (0..1 of the clip) then falls away."""
    t = timeline(duration)
    x = np.linspace(0.0, 1.0, len(t))
    up = np.clip(x / max(1e-4, peak_at), 0.0, 1.0) ** exponent
    down = np.clip((1.0 - x) / max(1e-4, 1.0 - peak_at), 0.0, 1.0) ** exponent
    return np.minimum(up, down)


def noise(duration: float, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    return rng.standard_normal(int(round(duration * SR)))


# --------------------------------------------------------------------------
# filters and space
# --------------------------------------------------------------------------


def lowpass(x: np.ndarray, cutoff: float) -> np.ndarray:
    """One-pole low pass, applied as a truncated exponential kernel.

    A sample-by-sample recurrence in Python is far too slow for minutes of
    audio, so the same filter is a convolution with its impulse response cut
    where the tail is inaudible (-80 dB).
    """
    a = 1.0 - math.exp(-TAU * float(cutoff) / SR)
    taps = int(math.ceil(math.log(1e-4) / math.log(max(1e-9, 1.0 - a))))
    taps = max(1, min(taps, 4096))
    kernel = a * (1.0 - a) ** np.arange(taps, dtype=np.float64)
    return np.convolve(x, kernel)[: len(x)]


def highpass(x: np.ndarray, cutoff: float) -> np.ndarray:
    return x - lowpass(x, cutoff)


def bandpass(x: np.ndarray, low: float, high: float) -> np.ndarray:
    return lowpass(highpass(x, low), high)


def reverb(x: np.ndarray, decay: float = 0.55, mix: float = 0.32, seed: int = 7) -> np.ndarray:
    """A cheap stereo-ish Schroeder tail: three comb taps plus one all-pass."""
    rng = np.random.default_rng(seed | 99)
    wet = np.zeros_like(x)
    for tap_ms, gain in ((47.0, 0.5), (71.0, 0.34), (109.0, 0.22)):
        tap = int(round(tap_ms * SR / 1000.0))
        if tap <= 0 or tap >= len(x):
            continue
        wet[tap:] += gain * x[:-tap]
    wet = lowpass(wet, 4200.0)
    wet *= np.exp(-np.linspace(0.0, 1.0, len(wet)) * decay * 6.0)
    wet = np.convolve(wet, np.array([0.7, -0.2, 0.35, -0.1, 0.12]))[: len(x)]
    # tiny diffusion, so repeated hits never sound identical
    wet += 0.02 * np.convolve(rng.standard_normal(len(x)), np.exp(-np.arange(40) / 9.0))[: len(x)]
    return (1.0 - mix) * x + mix * wet


def normalise(x: np.ndarray, peak: float = 0.92) -> np.ndarray:
    top = float(np.max(np.abs(x))) if len(x) else 0.0
    if top <= 1e-9:
        return x
    return x * (peak / top)


def fade_edges(x: np.ndarray, edge: float = 0.004) -> np.ndarray:
    n = int(round(edge * SR))
    if n <= 0 or len(x) <= 2 * n:
        return x
    x = x.copy()
    x[:n] *= np.linspace(0.0, 1.0, n)
    x[-n:] *= np.linspace(1.0, 0.0, n)
    return x


def mix(*parts) -> np.ndarray:
    length = max(len(p) for p in parts)
    out = np.zeros(length)
    for p in parts:
        out[: len(p)] += p
    return out


# --------------------------------------------------------------------------
# the sounds
# --------------------------------------------------------------------------


def arcane_bolt() -> np.ndarray:
    dur = 0.20
    zap = sine(sweep(1400.0, 380.0, dur), phase=0.0) * env_ad(dur, 0.004, 0.10)
    spark = bandpass(noise(dur, 11), 2400.0, 7200.0) * env_ad(dur, 0.002, 0.05)
    return mix(zap * 0.8, spark * 0.45)


def arcane_blast() -> np.ndarray:
    dur = 0.50
    boom = sine(sweep(150.0, 52.0, dur, exp=False)) * env_ad(dur, 0.006, 0.30, 1.6)
    grit = lowpass(noise(dur, 12), 900.0) * env_ad(dur, 0.004, 0.22)
    return reverb(mix(boom, grit * 0.6), decay=0.3, mix=0.2)


def mana_lance() -> np.ndarray:
    dur = 0.38
    whoosh = bandpass(noise(dur, 13), 700.0, 5200.0) * swell(dur, 0.35, 1.6)
    tone = sine(sweep(320.0, 1900.0, dur)) * env_ad(dur, 0.02, 0.18)
    return mix(tone * 0.55, whoosh * 0.8)


def gravity_well() -> np.ndarray:
    dur = 0.85
    t = timeline(dur)
    wobble = 1.0 + 0.06 * np.sin(TAU * 3.1 * t)
    low = sine(72.0 * wobble) * env_adsr(dur, 0.05, 0.25)
    sub = sine(sweep(60.0, 34.0, dur, exp=False)) * env_adsr(dur, 0.08, 0.3)
    air = lowpass(noise(dur, 14), 320.0) * env_adsr(dur, 0.12, 0.4)
    return mix(low * 0.7, sub * 0.6, air * 0.35)


def blink() -> np.ndarray:
    dur = 0.26
    air = bandpass(noise(dur, 15), 1200.0, 9000.0) * swell(dur, 0.25, 2.2)
    ping = sine(sweep(2400.0, 900.0, dur)) * env_ad(dur, 0.002, 0.05)
    return mix(air * 0.75, ping * 0.25)


def ward() -> np.ndarray:
    dur = 0.70
    bell = sine(1174.0, dur) * 0.5 + sine(1568.0, dur) * 0.35 + sine(2349.0, dur) * 0.2
    body = bell * env_ad(dur, 0.006, 0.22)
    shimmer = bandpass(noise(dur, 16), 4000.0, 11000.0) * env_ad(dur, 0.03, 0.08)
    return reverb(mix(body, shimmer * 0.18), decay=0.45, mix=0.32)


def sigil() -> np.ndarray:
    dur = 0.55
    t = timeline(dur)
    wobble = 1.0 + 0.02 * np.sin(TAU * 5.0 * t)
    hum = sine(sweep(196.0, 294.0, dur) * wobble) * env_adsr(dur, 0.06, 0.3)
    top = sine(sweep(392.0, 588.0, dur)) * 0.25 * env_adsr(dur, 0.09, 0.3)
    return reverb(mix(hum, top), decay=0.35, mix=0.25)


def arcane_orbit() -> np.ndarray:
    dur = 0.42
    t = timeline(dur)
    spin = 1.0 + 0.03 * np.sin(TAU * 7.0 * t)
    a = sine(523.25 * spin) * env_ad(dur, 0.01, 0.16)
    b = sine(659.25 / spin) * 0.6 * env_ad(dur, 0.02, 0.14)
    return mix(a, b)


def time_warp() -> np.ndarray:
    dur = 0.60
    rise = bandpass(noise(dur, 17), 300.0, 4000.0) * swell(dur, 0.55, 1.4)
    tick = sine(880.0, 0.06) * env_ad(0.06, 0.001, 0.02)
    tail = np.zeros(len(timeline(dur)))
    tail[: len(tick)] += tick * 0.35
    return reverb(mix(rise * 0.8, tail), decay=0.3, mix=0.25)


def meteor() -> np.ndarray:
    dur = 0.95
    fall = sine(sweep(420.0, 58.0, 0.55, exp=False)) * env_ad(0.55, 0.02, 0.3, 1.4)
    impact = np.zeros(len(timeline(dur)))
    hit = mix(sine(sweep(120.0, 40.0, 0.55, exp=False)) * env_ad(0.55, 0.004, 0.4, 2.6),
              lowpass(noise(0.55, 18), 700.0) * env_ad(0.55, 0.002, 0.35))
    start = len(fall)
    impact[start:] += hit[: len(impact) - start]
    return reverb(mix(fall * 0.5, impact), decay=0.4, mix=0.3)


def mace() -> np.ndarray:
    dur = 0.22
    thump = sine(sweep(120.0, 62.0, dur, exp=False)) * env_ad(dur, 0.002, 0.10, 2.4)
    crack = highpass(noise(dur, 19), 1600.0) * env_ad(dur, 0.001, 0.05, 3.0)
    return mix(thump, crack * 0.4)


def mend() -> np.ndarray:
    dur = 0.60
    a = sine(587.33, dur) * env_ad(dur, 0.02, 0.25)
    b = np.zeros(len(timeline(dur)))
    second = sine(880.0, 0.45) * env_ad(0.45, 0.02, 0.2)
    b[: len(second)] += second * 0.7
    return reverb(mix(a, b), decay=0.4, mix=0.35)


def zeal() -> np.ndarray:
    dur = 0.55
    brass = harmonics(196.0, dur, 9, tilt=1.15) * env_adsr(dur, 0.05, 0.2)
    rise = harmonics(294.0, dur, 7, tilt=1.2) * swell(dur, 0.4, 1.5) * 0.5
    return mix(brass * 0.7, rise * 0.5)


def swiftness() -> np.ndarray:
    dur = 0.34
    air = bandpass(noise(dur, 20), 1800.0, 12000.0) * swell(dur, 0.3, 1.8)
    chime = sine(sweep(1320.0, 1760.0, dur)) * env_ad(dur, 0.01, 0.12)
    return mix(air * 0.7, chime * 0.3)


def warding_light() -> np.ndarray:
    dur = 0.80
    pad = (sine(440.0, dur) + sine(554.37, dur) * 0.6 + sine(659.25, dur) * 0.45) * env_adsr(dur, 0.12, 0.35)
    sparkle = bandpass(noise(dur, 21), 5000.0, 12000.0) * env_ad(dur, 0.05, 0.1)
    return reverb(mix(pad * 0.55, sparkle * 0.12), decay=0.4, mix=0.35)


def hymn_of_renewal() -> np.ndarray:
    dur = 0.90
    chord = (sine(392.0, dur) + sine(493.88, dur) * 0.7 + sine(587.33, dur) * 0.6 + sine(783.99, dur) * 0.3)
    swell_body = chord * swell(dur, 0.35, 1.3)
    return reverb(swell_body * 0.6, decay=0.5, mix=0.4)


def sanctuary() -> np.ndarray:
    dur = 1.00
    low = (sine(98.0, dur) + sine(146.83, dur) * 0.5) * env_adsr(dur, 0.15, 0.5)
    high = sine(587.33, dur) * env_ad(dur, 0.1, 0.35) * 0.3
    return reverb(mix(low * 0.6, high), decay=0.55, mix=0.4)


def consecration() -> np.ndarray:
    dur = 0.75
    rumble = lowpass(noise(dur, 22), 240.0) * env_adsr(dur, 0.05, 0.4)
    sub = sine(sweep(70.0, 48.0, dur, exp=False)) * env_adsr(dur, 0.04, 0.35)
    spark = bandpass(noise(dur, 23), 3000.0, 9000.0) * env_ad(dur, 0.02, 0.06)
    return reverb(mix(rumble * 0.6, sub * 0.5, spark * 0.12), decay=0.4, mix=0.3)


def absolution() -> np.ndarray:
    dur = 1.10
    bells = (sine(523.25, dur) + sine(659.25, dur) * 0.7 + sine(783.99, dur) * 0.6 + sine(1046.5, dur) * 0.35)
    wash = bells * swell(dur, 0.30, 1.2)
    air = bandpass(noise(dur, 24), 600.0, 8000.0) * swell(dur, 0.5, 2.0)
    return reverb(mix(wash * 0.5, air * 0.35), decay=0.5, mix=0.42)


def hit() -> np.ndarray:
    dur = 0.09
    body = sine(sweep(260.0, 140.0, dur, exp=False)) * env_ad(dur, 0.001, 0.04, 3.0)
    click = highpass(noise(dur, 25), 3000.0) * env_ad(dur, 0.001, 0.02, 4.0)
    return mix(body, click * 0.5)


def crit() -> np.ndarray:
    dur = 0.20
    body = sine(sweep(420.0, 180.0, dur, exp=False)) * env_ad(dur, 0.001, 0.06, 2.6)
    ring = (sine(1760.0, dur) + sine(2640.0, dur) * 0.5) * env_ad(dur, 0.001, 0.05)
    return mix(body, ring * 0.4)


def player_hurt() -> np.ndarray:
    dur = 0.28
    thud = sine(sweep(150.0, 70.0, dur, exp=False)) * env_ad(dur, 0.002, 0.12, 2.2)
    sting = sine(233.08, dur) * env_ad(dur, 0.004, 0.09) * 0.4
    return mix(thud, sting)


def gem_pickup() -> np.ndarray:
    dur = 0.10
    blip = sine(sweep(1180.0, 1660.0, dur)) * env_ad(dur, 0.002, 0.04, 3.5)
    return blip


def level_up() -> np.ndarray:
    notes = [523.25, 659.25, 783.99, 1046.5]
    parts = []
    length = 0.0
    for i, freq in enumerate(notes):
        start = i * 0.085
        tone = sine(freq, 0.34) * env_ad(0.34, 0.004, 0.16, 2.2)
        pad = np.zeros(int(round((start + 0.34) * SR)))
        pad[int(round(start * SR)):] += tone[: len(pad) - int(round(start * SR))]
        parts.append(pad)
    out = mix(*parts)
    return reverb(out, decay=0.35, mix=0.3)


def card_pick() -> np.ndarray:
    dur = 0.30
    click = highpass(noise(0.02, 26), 2500.0) * env_ad(0.02, 0.001, 0.01, 4.0)
    chime = sine(880.0, dur) * env_ad(dur, 0.005, 0.12)
    tail = np.zeros(len(timeline(dur)))
    tail[: len(click)] += click * 0.5
    return reverb(mix(chime * 0.5, tail), decay=0.3, mix=0.3)


def run_survived() -> np.ndarray:
    dur = 1.60
    chord = (sine(392.0, dur) + sine(493.88, dur) * 0.8 + sine(587.33, dur) * 0.7 + sine(784.0, dur) * 0.4)
    body = chord * swell(dur, 0.25, 1.2)
    return reverb(body * 0.55, decay=0.5, mix=0.42)


def run_fell() -> np.ndarray:
    dur = 1.40
    a = sine(sweep(300.0, 150.0, 0.9, exp=False)) * env_adsr(0.9, 0.01, 0.5)
    b = sine(110.0, dur) * env_adsr(dur, 0.02, 0.6) * 0.6
    out = np.zeros(len(timeline(dur)))
    out[: len(a)] += a * 0.5
    out[: len(b)] += b * 0.5
    return reverb(out, decay=0.5, mix=0.35)


def boss_spawn() -> np.ndarray:
    dur = 1.30
    horn = harmonics(73.42, dur, 12, tilt=1.05) * env_adsr(dur, 0.12, 0.5)
    second = harmonics(110.0, dur, 8, tilt=1.1) * env_adsr(dur, 0.2, 0.5) * 0.5
    return reverb(mix(horn * 0.6, second * 0.4), decay=0.5, mix=0.35)


def ui_click() -> np.ndarray:
    dur = 0.06
    tick = sine(1500.0, dur) * env_ad(dur, 0.001, 0.012, 4.0)
    return tick


def flute_phrase(pitches: tuple[float, ...], note_length: float) -> np.ndarray:
    phrase = np.zeros(round((len(pitches) * note_length + 0.05) * SR))
    for i, pitch in enumerate(pitches):
        t = timeline(note_length)
        phase = 2.0 * np.pi * pitch * t + 0.21 * np.sin(2.0 * np.pi * 5.2 * t)
        flute = np.sin(phase) + 0.18 * np.sin(2.0 * phase) + 0.06 * np.sin(3.0 * phase)
        breath = bandpass(noise(note_length, 431 + i), 450.0, 2600.0)[:len(t)]
        start = round(i * note_length * SR)
        phrase[start:start + len(t)] += (flute + 0.07 * breath) * env_adsr(note_length, 0.028, 0.062)
    return reverb(phrase, decay=0.28, mix=0.16)


def pied_piper() -> np.ndarray:
    return flute_phrase((587.33, 698.46, 880.00, 783.99), 0.17)


def bard_song() -> np.ndarray:
    return flute_phrase((523.25, 659.25, 783.99), 0.115)


SFX = {
    "pied_piper": pied_piper,
    "bard_song": bard_song,
    "arcane_bolt": arcane_bolt,
    "arcane_blast": arcane_blast,
    "mana_lance": mana_lance,
    "gravity_well": gravity_well,
    "blink": blink,
    "ward": ward,
    "sigil": sigil,
    "arcane_orbit": arcane_orbit,
    "time_warp": time_warp,
    "meteor": meteor,
    "mace": mace,
    "mend": mend,
    "zeal": zeal,
    "swiftness": swiftness,
    "warding_light": warding_light,
    "hymn_of_renewal": hymn_of_renewal,
    "sanctuary": sanctuary,
    "consecration": consecration,
    "absolution": absolution,
    "hit": hit,
    "crit": crit,
    "player_hurt": player_hurt,
    "gem_pickup": gem_pickup,
    "level_up": level_up,
    "card_pick": card_pick,
    "run_survived": run_survived,
    "run_fell": run_fell,
    "boss_spawn": boss_spawn,
    "ui_click": ui_click,
}


# --------------------------------------------------------------------------
# the bed
# --------------------------------------------------------------------------

# D minor pentatonic, low octave up to a shimmering register. The bed is a
# drone and a few bells, not a tune: it has to sit under a fight for two and a
# half minutes without demanding attention.
PENTATONIC = [146.83, 174.61, 196.0, 220.0, 261.63, 293.66, 349.23, 392.0, 440.0, 523.25]


def ambient_bed() -> np.ndarray:
    total = MUSIC_SECONDS + MUSIC_CROSSFADE
    t = timeline(total)
    rng = np.random.default_rng(20261128)

    # Drone: two slow detuned low voices plus a fifth above.
    drone = np.zeros_like(t)
    for freq, amp, lfo in ((73.42, 0.5, 0.031), (110.0, 0.34, 0.047), (146.83, 0.2, 0.023)):
        drift = 1.0 + 0.0022 * np.sin(TAU * lfo * t + rng.uniform(0.0, TAU))
        swell_amp = 0.7 + 0.3 * np.sin(TAU * (lfo * 0.6) * t + rng.uniform(0.0, TAU))
        drone += amp * swell_amp * (np.sin(TAU * freq * drift * t) + 0.25 * np.sin(TAU * 2.0 * freq * t))

    # Pad: three softly detuned voices, low-passed, breathing with a slow LFO.
    pad = np.zeros_like(t)
    for freq, amp in ((146.83, 0.30), (174.61, 0.22), (220.0, 0.26)):
        for detune in (-0.35, 0.0, 0.4):
            pad += amp * 0.33 * np.sin(TAU * (freq + detune) * t + rng.uniform(0.0, TAU))
    pad = lowpass(pad, 900.0)
    breath = 0.55 + 0.45 * np.sin(TAU * 0.05 * t)
    pad *= breath

    # Wind: filtered noise, always there, never loud.
    wind = lowpass(noise(total, 31), 520.0)
    wind *= 0.35 + 0.25 * np.sin(TAU * 0.013 * t + 1.1)

    bed = drone * 0.55 + pad * 0.5 + wind * 0.28

    # Bells: sparse, wide, decaying for seconds. Each one is a struck partial
    # stack with a little detune, panned by index for width.
    left = np.zeros_like(t)
    right = np.zeros_like(t)
    for i in range(26):
        start = float(rng.uniform(1.0, total - 6.0))
        freq = float(PENTATONIC[int(rng.integers(2, len(PENTATONIC)))])
        dur = float(rng.uniform(3.2, 6.0))
        bell = (np.sin(TAU * freq * (1.0 + rng.uniform(-0.002, 0.002)) * timeline(dur))
                + 0.5 * np.sin(TAU * freq * 2.01 * timeline(dur))
                + 0.28 * np.sin(TAU * freq * 3.03 * timeline(dur)))
        bell *= env_ad(dur, 0.01, 0.4, 2.6)
        bell *= float(rng.uniform(0.10, 0.22))
        bell = reverb(bell, decay=0.4, mix=0.5, seed=int(rng.integers(1, 999)))
        at = int(round(start * SR))
        end = min(len(t), at + len(bell))
        span = end - at
        pan = float(rng.uniform(0.15, 0.85))
        left[at:end] += bell[:span] * (1.0 - pan)
        right[at:end] += bell[:span] * pan

    left += bed
    right += bed
    peak = max(float(np.max(np.abs(left))), float(np.max(np.abs(right))), 1e-9)
    left = left * (0.55 / peak)
    right = right * (0.55 / peak)
    stereo = np.stack([left, right], axis=1)
    return loop_seam(stereo, MUSIC_CROSSFADE)


def loop_seam(stereo: np.ndarray, fade_seconds: float) -> np.ndarray:
    """Bend the tail onto the head so the loop point is a blend, not a click."""
    n = int(round((MUSIC_SECONDS) * SR))
    f = int(round(fade_seconds * SR))
    body = stereo[:n].copy()
    tail = stereo[n: n + f]
    if len(tail) < f:
        pad = np.zeros((f - len(tail), stereo.shape[1]))
        tail = np.vstack([tail, pad])
    w = np.linspace(0.0, 1.0, f)[:, None]
    body[:f] = body[:f] * (1.0 - w) + tail * w
    return body


# --------------------------------------------------------------------------
# writing
# --------------------------------------------------------------------------


def write_wav(path: str, mono: np.ndarray) -> None:
    data = np.clip(mono, -1.0, 1.0)
    pcm = (data * 32767.0).astype("<i2")
    with wave.open(path, "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SR)
        handle.writeframes(pcm.tobytes())


def write_stereo_ogg(path: str, stereo: np.ndarray) -> None:
    candidates = [
        shutil.which("ffmpeg"),
        shutil.which("ffmpeg.exe"),
        r"D:\GameDev\bin\ffmpeg.cmd",
        r"D:\GameDev\bin\ffmpeg.exe",
    ]
    ffmpeg = next((path for path in candidates if path and os.path.exists(path)), None)
    if not ffmpeg:
        raise SystemExit("ffmpeg is required to encode the music bed")
    data = np.clip(stereo, -1.0, 1.0)
    pcm = (data * 32767.0).astype("<i2")
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as handle:
        temp = handle.name
        handle.write(b"RIFF")
        handle.write((36 + pcm.nbytes).to_bytes(4, "little"))
        handle.write(b"WAVEfmt ")
        handle.write((16).to_bytes(4, "little"))
        handle.write((1).to_bytes(2, "little"))
        handle.write((2).to_bytes(2, "little"))
        handle.write(SR.to_bytes(4, "little"))
        handle.write((SR * 4).to_bytes(4, "little"))
        handle.write((4).to_bytes(2, "little"))
        handle.write((16).to_bytes(2, "little"))
        handle.write(b"data")
        handle.write(pcm.nbytes.to_bytes(4, "little"))
        handle.write(pcm.tobytes())
    try:
        subprocess.run([ffmpeg, "-y", "-loglevel", "error", "-i", temp, "-c:a", "libvorbis", "-q:a", "3", path],
                       check=True)
    finally:
        os.unlink(temp)


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Rebuild the game's audio.")
    parser.add_argument("--sfx-only", action="store_true")
    parser.add_argument("--music-only", action="store_true")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args(argv)

    os.makedirs(SFX_DIR, exist_ok=True)
    os.makedirs(MUSIC_DIR, exist_ok=True)

    if args.check:
        missing = []
        for name in SFX:
            if not os.path.exists(os.path.join(SFX_DIR, name + ".wav")):
                missing.append("sfx/" + name + ".wav")
        if not os.path.exists(os.path.join(MUSIC_DIR, MUSIC_NAME + ".ogg")):
            missing.append("music/" + MUSIC_NAME + ".ogg")
        print("missing %d" % len(missing))
        for name in missing:
            print("  " + name)
        return 1 if missing else 0

    if not args.music_only:
        for name, maker in SFX.items():
            mono = normalise(fade_edges(maker()), 0.85)
            write_wav(os.path.join(SFX_DIR, name + ".wav"), mono)
            print("sfx/%s.wav %.2fs" % (name, len(mono) / SR))

    if not args.sfx_only:
        bed = ambient_bed()
        write_stereo_ogg(os.path.join(MUSIC_DIR, MUSIC_NAME + ".ogg"), bed)
        print("music/%s.ogg %.1fs" % (MUSIC_NAME, len(bed) / SR))

    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
