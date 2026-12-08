#!/usr/bin/env python3
"""Deterministic DSP generator for GEN-07 firearms, footsteps, modular door, and ambience WAVs."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
import wave

import numpy as np

REPO = Path(__file__).resolve().parents[1]
AUDIO_DIR = REPO / "client/audio"
SR = 44100


def write_wav(path: Path, samples: np.ndarray) -> None:
    if not np.all(np.isfinite(samples)):
        raise ValueError(f"Non-finite audio samples for {path.name}")
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = np.clip(samples * 32767.0, -32767, 32767).astype(np.int16)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def moving_avg(x: np.ndarray, width: int) -> np.ndarray:
    if width <= 1:
        return x
    k = np.ones(width, dtype=np.float32) / float(width)
    return np.convolve(x, k, mode="same")


def make_loop_noise(duration_s: float, seed: int, smooth_samples: int) -> np.ndarray:
    """Create a seamless circular noise bed by smooth periodic filtering + crossfade."""
    rng = np.random.default_rng(seed)
    n = int(SR * duration_s)
    white = rng.standard_normal(n).astype(np.float32)
    # Periodic wraparound box filter for zero loop discontinuity
    pad = smooth_samples
    wrapped = np.concatenate([white[-pad:], white, white[:pad]])
    filt = moving_avg(wrapped, smooth_samples)[pad:pad + n]
    return filt / max(float(np.max(np.abs(filt))), 1e-6)


def main() -> None:
    rng = np.random.default_rng(4207)

    # 1. Suppressed HK MP5-SD (tight subsonic pop + gas bleed + crisp bolt click)
    n_mp5 = int(SR * 0.14)
    t = np.arange(n_mp5, dtype=np.float32) / SR
    thump = np.sin(2.0 * np.pi * (190.0 * np.exp(-t * 48.0) + 72.0) * t) * np.exp(-t * 44.0) * 0.55
    puff = moving_avg(rng.standard_normal(n_mp5).astype(np.float32), 5) * np.exp(-t * 36.0) * 0.42
    # High-passed suppressor bleed + bolt snap
    hi_noise = rng.standard_normal(n_mp5).astype(np.float32)
    bleed = (hi_noise - moving_avg(hi_noise, 4)) * np.exp(-t * 28.0) * 0.30
    bolt = np.sin(2.0 * np.pi * 2400.0 * np.maximum(0.0, t - 0.016)) * np.exp(-np.maximum(0.0, t - 0.016) * 260.0) * (t >= 0.016) * 0.25
    mp5 = (thump + puff + bleed + bolt) * 0.48
    mp5[:32] *= np.linspace(0.0, 1.0, 32)
    write_wav(AUDIO_DIR / "sfx_mp5sd.wav", mp5)

    # 2. Beretta M9 9mm crack + mechanical slide cycle
    n_m9 = int(SR * 0.22)
    t = np.arange(n_m9, dtype=np.float32) / SR
    crack_n = rng.standard_normal(n_m9).astype(np.float32)
    snap = (crack_n - 0.4 * moving_avg(crack_n, 8)) * np.exp(-t * 28.0) * 0.85
    body = np.sin(2.0 * np.pi * (340.0 * np.exp(-t * 32.0) + 105.0) * t) * np.exp(-t * 24.0) * 0.72
    slide_t = np.maximum(0.0, t - 0.048)
    slide = np.sin(2.0 * np.pi * 3100.0 * slide_t) * np.exp(-slide_t * 190.0) * (t >= 0.048) * 0.22
    m9 = (snap + body + slide)
    m9 = m9 / max(float(np.max(np.abs(m9))), 1e-6) * 0.88
    m9[:24] *= np.linspace(0.0, 1.0, 24)
    write_wav(AUDIO_DIR / "sfx_m9.wav", m9)

    # 3. Concrete boot footstep
    n_fc = int(SR * 0.13)
    t = np.arange(n_fc, dtype=np.float32) / SR
    heel = np.sin(2.0 * np.pi * (155.0 * np.exp(-t * 42.0) + 65.0) * t) * np.exp(-t * 46.0) * 0.65
    grit = (rng.standard_normal(n_fc).astype(np.float32) - moving_avg(rng.standard_normal(n_fc).astype(np.float32), 6)) * np.exp(-t * 62.0) * 0.35
    fc = (heel + grit) * 0.45
    fc[:24] *= np.linspace(0.0, 1.0, 24)
    write_wav(AUDIO_DIR / "sfx_footstep_concrete.wav", fc)

    # 4. Offworld dirt/gravel footstep
    n_fd = int(SR * 0.15)
    t = np.arange(n_fd, dtype=np.float32) / SR
    thud = np.sin(2.0 * np.pi * (105.0 * np.exp(-t * 35.0) + 52.0) * t) * np.exp(-t * 34.0) * 0.50
    crunch = moving_avg(rng.standard_normal(n_fd).astype(np.float32), 4) * np.exp(-t * 28.0) * 0.55
    fd = (thud + crunch) * 0.42
    fd[:40] *= np.linspace(0.0, 1.0, 40)
    write_wav(AUDIO_DIR / "sfx_footstep_dirt.wav", fd)

    # 5. Modular bulkhead door slide
    n_door = int(SR * 0.42)
    t = np.arange(n_door, dtype=np.float32) / SR
    latch = np.sin(2.0 * np.pi * 620.0 * t) * np.exp(-t * 95.0) * 0.55
    slide_env = np.maximum(0.0, np.sin(np.pi * np.clip((t - 0.03) / 0.36, 0.0, 1.0))) ** 1.4
    slide_air = (moving_avg(rng.standard_normal(n_door).astype(np.float32), 6) - moving_avg(rng.standard_normal(n_door).astype(np.float32), 28)) * slide_env * 0.60
    stop_t = np.maximum(0.0, t - 0.34)
    stop = np.sin(2.0 * np.pi * 115.0 * stop_t) * np.exp(-stop_t * 65.0) * (t >= 0.34) * 0.45
    door = (latch + slide_air + stop) * 0.62
    write_wav(AUDIO_DIR / "sfx_modular_door.wav", door)

    # 6. Ambience beds (6.0s exact integer cycles -> seamless loop)
    dur = 6.0
    n_amb = int(SR * dur)
    ta = np.arange(n_amb, dtype=np.float32) / SR

    # SGC Cheyenne Mountain facility hum & HVAC airflow
    sgc_hvac = make_loop_noise(dur, 7101, 80) * 0.35 + make_loop_noise(dur, 7102, 22) * 0.14
    sgc_hum = (
        0.38 * np.sin(2.0 * np.pi * 60.0 * ta)
        + 0.18 * np.sin(2.0 * np.pi * 120.0 * ta)
        + 0.08 * np.sin(2.0 * np.pi * 180.0 * ta)
    ) * (0.92 + 0.08 * np.sin(2.0 * np.pi * (1.0 / 3.0) * ta))
    write_wav(AUDIO_DIR / "amb_sgc_hum.wav", (sgc_hvac + sgc_hum) * 0.12)

    # Goa'uld obsidian temple / Ha'tak mothership atmospheric synth drone (6.0s seamless loop)
    g_air_lo = make_loop_noise(dur, 7201, 150)
    g_air_hi = make_loop_noise(dur, 7202, 28)
    g_air = (g_air_lo * 0.28 + (g_air_hi - g_air_lo) * 0.14) * (
        0.78 + 0.22 * np.sin(2.0 * np.pi * (1.0 / 6.0) * ta + 0.4)
    )
    f0 = 46.0  # D#1/F#1 dark pyramid fundamental (276 exact cycles / 6s)
    vibrato = 0.08 * np.sin(2.0 * np.pi * (2.0 / 6.0) * ta)
    brass_lfo = 0.55 + 0.45 * np.sin(2.0 * np.pi * (1.0 / 6.0) * ta - 1.1)
    choir_lfo = 0.50 + 0.50 * np.cos(2.0 * np.pi * (3.0 / 6.0) * ta)
    g_drone = (
        0.44 * np.sin(2.0 * np.pi * f0 * ta + vibrato)
        + 0.24 * np.sin(2.0 * np.pi * (f0 * 1.5) * ta + 0.7 * vibrato)
        + 0.15 * np.sin(2.0 * np.pi * (f0 * 2.0) * ta)
        + 0.12 * brass_lfo * np.sin(2.0 * np.pi * (f0 * 3.0) * ta + 0.35 * np.sin(2.0 * np.pi * (4.0 / 6.0) * ta))
        + 0.09 * brass_lfo * np.sin(2.0 * np.pi * (f0 * 3.1666667) * ta + 0.6)
        + 0.06 * choir_lfo * np.sin(2.0 * np.pi * (f0 * 6.0) * ta)
    ) * (0.86 + 0.14 * np.sin(2.0 * np.pi * (1.0 / 6.0) * ta))
    write_wav(AUDIO_DIR / "amb_goauld_drone.wav", (g_air + g_drone) * 0.15)

    # Offworld alpine wind bed
    wind_low = make_loop_noise(dur, 7301, 110) * (0.65 + 0.35 * np.sin(2.0 * np.pi * (1.0 / 6.0) * ta))
    wind_breeze = make_loop_noise(dur, 7302, 34) * (0.35 + 0.25 * np.cos(2.0 * np.pi * (2.0 / 6.0) * ta))
    write_wav(AUDIO_DIR / "amb_offworld_wind.wav", (wind_low + wind_breeze) * 0.14)

    # 7. Articulated 20-blade Trinium Iris close & open (1.65 s synchronized to SGCGateTrim)
    iris_dur = 1.65
    n_iris = int(SR * iris_dur)
    ti = np.arange(n_iris, dtype=np.float32) / SR
    rng_iris = np.random.default_rng(6801)
    glide_raw = rng_iris.standard_normal(n_iris).astype(np.float32)
    glide_band = moving_avg(glide_raw, 5) - moving_avg(glide_raw, 28)

    # Close: hydraulic release -> radial metallic iris blades sweeping inward -> sealed lock thud
    close_env = np.maximum(0.0, np.sin(np.pi * np.clip((ti - 0.04) / 1.44, 0.0, 1.0))) ** 0.85
    close_servo_phase = np.cumsum(2.0 * np.pi * (145.0 + 135.0 * np.sin(np.pi * np.clip(ti / 1.5, 0.0, 1.0))) / SR)
    close_servo = (0.28 * np.sin(close_servo_phase) + 0.10 * np.sin(2.0 * close_servo_phase)) * close_env
    close_clicks = np.zeros(n_iris, dtype=np.float32)
    for k in range(20):
        tk = 0.12 + k * 0.064
        dt = np.maximum(0.0, ti - tk)
        mask = ti >= tk
        close_clicks += np.sin(2.0 * np.pi * (820.0 + k * 24.0) * dt) * np.exp(-dt * 115.0) * mask * 0.09
    rel_thump = np.sin(2.0 * np.pi * 110.0 * ti) * np.exp(-ti * 45.0) * 0.42
    lock_dt = np.maximum(0.0, ti - 1.45)
    lock_mask = ti >= 1.45
    lock_thud = (
        0.65 * np.sin(2.0 * np.pi * (95.0 * np.exp(-lock_dt * 18.0) + 42.0) * lock_dt) * np.exp(-lock_dt * 24.0)
        + 0.24 * np.sin(2.0 * np.pi * 1140.0 * lock_dt) * np.exp(-lock_dt * 42.0)
    ) * lock_mask
    iris_close = (glide_band * close_env * 0.52 + close_servo + close_clicks + rel_thump + lock_thud) * 0.72
    iris_close[-400:] *= np.linspace(1.0, 0.0, 400)
    write_wav(AUDIO_DIR / "sfx_iris_close.wav", iris_close)

    # Open: magnetic unlatch -> accelerated outer blade retraction -> damped housing stop + hiss
    open_env = np.maximum(0.0, np.sin(np.pi * np.clip((ti - 0.08) / 1.42, 0.0, 1.0))) ** 0.90
    open_servo_phase = np.cumsum(2.0 * np.pi * (285.0 - 155.0 * np.clip(ti / 1.55, 0.0, 1.0)) / SR)
    open_servo = (0.26 * np.sin(open_servo_phase) + 0.09 * np.sin(2.0 * open_servo_phase)) * open_env
    open_clicks = np.zeros(n_iris, dtype=np.float32)
    for k in range(20):
        tk = 0.10 + k * 0.064
        dt = np.maximum(0.0, ti - tk)
        mask = ti >= tk
        open_clicks += np.sin(2.0 * np.pi * (1260.0 - k * 22.0) * dt) * np.exp(-dt * 110.0) * mask * 0.085
    unlatch = (
        0.48 * np.sin(2.0 * np.pi * 980.0 * ti) * np.exp(-ti * 58.0)
        + 0.36 * np.sin(2.0 * np.pi * 130.0 * ti) * np.exp(-ti * 38.0)
    )
    stop_dt = np.maximum(0.0, ti - 1.44)
    stop_mask = ti >= 1.44
    retract_stop = (
        0.45 * np.sin(2.0 * np.pi * 78.0 * stop_dt) * np.exp(-stop_dt * 30.0)
        + (moving_avg(rng_iris.standard_normal(n_iris).astype(np.float32), 2) - moving_avg(rng_iris.standard_normal(n_iris).astype(np.float32), 18))
        * np.exp(-stop_dt * 14.0)
        * 0.22
    ) * stop_mask
    iris_open = (glide_band * open_env * 0.48 + open_servo + open_clicks + unlatch + retract_stop) * 0.72
    iris_open[-400:] *= np.linspace(1.0, 0.0, 400)
    write_wav(AUDIO_DIR / "sfx_iris_open.wav", iris_open)

    # 8. Death Glider heavy wing-cannon plasma blast (distinct from handheld Jaffa staff blast)
    n_gp = int(SR * 0.48)
    tg = np.arange(n_gp, dtype=np.float32) / SR
    rng_gp = np.random.default_rng(6802)
    gp_chirp = np.sin(2.0 * np.pi * (1550.0 * np.exp(-tg * 34.0) + 185.0) * tg) * np.exp(-tg * 12.0) * 0.58
    gp_punch = np.sin(2.0 * np.pi * (140.0 * np.exp(-tg * 22.0) + 46.0) * tg) * np.exp(-tg * 10.5) * 0.65
    gp_tail = (
        moving_avg(rng_gp.standard_normal(n_gp).astype(np.float32), 4)
        - moving_avg(rng_gp.standard_normal(n_gp).astype(np.float32), 20)
    ) * np.exp(-tg * 8.5) * (0.75 + 0.25 * np.sin(2.0 * np.pi * 28.0 * tg)) * 0.46
    glider_plasma = (gp_chirp + gp_punch + gp_tail) * 0.72
    glider_plasma[:24] *= np.linspace(0.0, 1.0, 24)
    glider_plasma[-240:] *= np.linspace(1.0, 0.0, 240)
    write_wav(AUDIO_DIR / "sfx_glider_plasma.wav", glider_plasma)

    hashes = {}
    for p in sorted(AUDIO_DIR.glob("*.wav")):
        hashes[p.name] = hashlib.sha256(p.read_bytes()).hexdigest()[:16]
    print(json.dumps({"audio_files": len(hashes), "sha256": hashes}, indent=2))


if __name__ == "__main__":
    main()
