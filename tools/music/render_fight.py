"""Renders the sounds a duel is made of: shots, hits, blocks, near misses and the knockout.

python tools/music/render_fight.py [name ...]

A laptop or a TV plays next to nothing below 200 Hz, and a sound that needs 30 ms to reach its peak reads as
late. So everything here starts at full force within a millisecond or two and carries its weight between
200 Hz and 4 kHz; the low end only adds body for those who can hear it. Each sound comes in a few takes, so
that a burst never repeats itself.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from synth import SR, bandpass, highpass, lowpass, t_axis, write_wav

OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio", "sfx")


class Take:
    """One rendering of a sound: a mono canvas that layers are added to."""

    def __init__(self, seconds, seed):
        self.t = t_axis(seconds)
        self.n = len(self.t)
        self.rng = np.random.default_rng(seed)
        self.out = np.zeros(self.n)

    def vary(self, amount=0.06):
        return 1.0 + self.rng.uniform(-amount, amount)

    def add(self, clip, at=0.0, gain=1.0):
        start = int(at * SR)
        end = min(start + len(clip), self.n)
        if end > start:
            self.out[start:end] += clip[: end - start] * gain

    def burst(self, lo, hi, tau, gain, at=0.0, attack=0.0004):
        """A band of noise that starts at once and dies away."""
        length = min(self.n, int((tau * 8.0 + attack) * SR))
        t = np.arange(length) / SR
        band = bandpass(self.rng.standard_normal(length + 512), lo, hi)[512:]
        band /= np.sqrt(np.mean(band ** 2)) + 1e-9
        self.add(band * np.exp(-t / tau) * np.clip(t / attack, 0, 1), at, gain * 0.5)

    def knock(self, start_hz, end_hz, tau, gain, at=0.0, glide=0.018, grit=0.0):
        """A struck body: a tone that drops in pitch. Grit folds in the overtones small speakers can play."""
        length = min(self.n, int(tau * 7.0 * SR))
        t = np.arange(length) / SR
        phase = 2 * np.pi * np.cumsum(end_hz + (start_hz - end_hz) * np.exp(-t / glide)) / SR
        tone = np.sin(phase + 0.5)
        if grit > 0.0:
            tone = np.tanh(tone * (1.0 + grit * 5.0))
        self.add(tone * np.exp(-t / tau) * np.clip(t / 0.0006, 0, 1), at, gain)

    def ring(self, partials, gain, at=0.0):
        """Metal: partials of (Hz, gain, decay)."""
        for hz, level, tau in partials:
            length = min(self.n, int(tau * 7.0 * SR))
            t = np.arange(length) / SR
            self.add(np.sin(2 * np.pi * hz * t + self.rng.uniform(0, 6.28)) * np.exp(-t / tau) * np.clip(t / 0.0004, 0, 1), at, level * gain)

    def grains(self, count, start, spread, lo, hi, gain):
        """Bits of debris, thinning out."""
        for _ in range(count):
            at = start + self.rng.exponential(spread)
            self.burst(lo * self.vary(0.25), hi * self.vary(0.25), self.rng.uniform(0.0015, 0.005), gain * self.rng.uniform(0.3, 1.0), at)

    def air(self, slaps, tail_tau, tail_gain, lo=280.0, hi=2600.0):
        """The world answering: a few slaps off the scenery, then the open air."""
        dry = self.out.copy()
        for at, gain in slaps:
            d = int(at * self.vary(0.08) * SR)
            if d < self.n:
                self.out[d:] += bandpass(dry[: self.n - d], lo, hi) * gain
        self.burst(lo, hi * 0.8, tail_tau, tail_gain, 0.012, 0.02)

    def master(self, drive, peak=0.89, width=0.12, floor_hz=45.0, low=1.0):
        """`low` turns down what lies below 220 Hz, before the drive glues it all together."""
        out = highpass(self.out, floor_hz)
        out -= lowpass(out, 220.0) * (1.0 - low)
        out = np.tanh(out * drive)
        fade = int(0.03 * SR)
        out[-fade:] *= np.linspace(1, 0, fade)
        side = highpass(np.concatenate([np.zeros(int(0.0007 * SR)), out])[: self.n], 500.0) * width
        stereo = np.stack([out + side, out - side], axis=1)
        return stereo / np.max(np.abs(stereo)) * peak


# --- Shots --------------------------------------------------------------------------------------------------

def shot_carbine(seed):
    s = Take(0.55, 3100 + seed)
    s.burst(2600, 11000, 0.0022, 1.5)
    s.burst(850 * s.vary(), 4200 * s.vary(), 0.013, 1.7)
    s.burst(240, 1100, 0.03, 1.1)
    s.knock(330 * s.vary(), 96, 0.034, 0.8, grit=0.5)
    s.ring([(2480, 0.5, 0.012), (3910, 0.35, 0.009)], 0.3, 0.031)
    s.air([(0.047, 0.16), (0.102, 0.1), (0.171, 0.06)], 0.085, 0.16)
    return s.master(1.5)


def shot_light(seed):
    s = Take(0.38, 3200 + seed)
    s.burst(3200, 12000, 0.0018, 1.4)
    s.burst(1300 * s.vary(), 5400 * s.vary(), 0.0085, 1.7)
    s.burst(420, 1500, 0.016, 0.8)
    s.knock(480 * s.vary(), 170, 0.018, 0.6, glide=0.01, grit=0.4)
    s.air([(0.041, 0.13), (0.09, 0.07)], 0.05, 0.1, 500, 3200)
    return s.master(1.35, 0.8)


def shot_heavy(seed):
    s = Take(0.8, 3300 + seed)
    s.burst(2200, 9000, 0.003, 1.4)
    s.burst(620 * s.vary(), 3200 * s.vary(), 0.02, 1.7)
    s.burst(170, 850, 0.055, 1.3)
    s.knock(250 * s.vary(), 66, 0.07, 1.0, glide=0.024, grit=0.7)
    s.burst(500, 2100, 0.018, 0.5, 0.028)
    s.air([(0.058, 0.2), (0.125, 0.13), (0.22, 0.08)], 0.15, 0.2, 220, 2200)
    return s.master(2.2, 0.93, low=0.6)


def shot_shotgun(seed):
    s = Take(0.95, 3400 + seed)
    # A handful of reports on top of each other is what makes it wide.
    for at, gain in ((0.0, 1.0), (0.0035, 0.8), (0.008, 0.65), (0.0135, 0.45)):
        s.burst(1800, 9000, 0.0025, 1.1 * gain, at)
        s.burst(500 * s.vary(0.15), 3600 * s.vary(0.15), 0.022, 1.2 * gain, at)
    s.burst(180, 1000, 0.075, 1.4)
    s.knock(230 * s.vary(), 58, 0.085, 1.0, glide=0.026, grit=0.8)
    s.air([(0.062, 0.24), (0.14, 0.15), (0.26, 0.09)], 0.2, 0.26, 220, 2600)
    return s.master(2.3, 0.95, 0.22, low=0.7)


def shot_sniper(seed):
    s = Take(1.5, 3500 + seed)
    s.burst(3000, 14000, 0.003, 2.3)
    s.burst(1000 * s.vary(), 6000 * s.vary(), 0.011, 2.0)
    s.burst(260, 1300, 0.045, 1.1)
    s.knock(300 * s.vary(), 72, 0.055, 0.9, glide=0.02, grit=0.6)
    # The report rolls down the valley.
    s.air([(0.085, 0.24), (0.19, 0.18), (0.34, 0.13), (0.56, 0.08), (0.83, 0.05)], 0.34, 0.24, 300, 2400)
    return s.master(1.9, 0.95, 0.2)


def shot_launcher(seed):
    s = Take(0.75, 3600 + seed)
    s.burst(1400, 6000, 0.003, 0.8)
    s.ring([(210 * s.vary(), 1.0, 0.055), (427, 0.6, 0.04), (668, 0.42, 0.03), (1130, 0.2, 0.018)], 0.9)
    s.burst(300, 1500, 0.035, 1.2)
    s.knock(280, 82, 0.06, 0.8, grit=0.5)
    s.burst(900, 3600, 0.07, 0.4, 0.05, 0.05)
    s.air([(0.07, 0.14), (0.15, 0.08)], 0.1, 0.12)
    return s.master(1.6, 0.9)


# --- Hits ---------------------------------------------------------------------------------------------------

def strike(seed):
    """A round finds a body: slap, knock, a bit of crunch. Over in a tenth of a second."""
    s = Take(0.24, 4100 + seed)
    s.burst(1500, 6500, 0.0045, 1.7)
    s.burst(550 * s.vary(0.12), 2100 * s.vary(0.12), 0.017, 1.5)
    s.knock(560 * s.vary(0.1), 165, 0.034, 1.1, glide=0.014, grit=0.5)
    s.burst(900, 2600, 0.006, 0.7, 0.014)
    s.knock(190, 88, 0.045, 0.5)
    return s.master(1.9, 0.93, 0.08, low=0.6)


def strike_heavy(seed):
    s = Take(0.42, 4200 + seed)
    s.burst(1300, 7500, 0.006, 1.8)
    s.burst(420 * s.vary(0.12), 1900 * s.vary(0.12), 0.034, 1.8)
    s.knock(430 * s.vary(0.1), 112, 0.06, 1.3, glide=0.018, grit=0.8)
    for at in (0.017, 0.031, 0.05):
        s.burst(700, 3400, 0.005, 1.0, at * s.vary(0.15))
    s.knock(170, 62, 0.085, 0.7, grit=0.4)
    s.air([(0.055, 0.14), (0.12, 0.07)], 0.06, 0.14)
    return s.master(2.6, 0.96, 0.12, low=0.45)


def knockout(seed):
    """The one that ends the round: the hit itself, a breath, then the weight comes down and rolls away."""
    s = Take(1.9, 4300 + seed)
    s.burst(1200, 9000, 0.009, 2.4)
    s.burst(380, 2300, 0.045, 2.0)
    s.knock(520, 95, 0.075, 1.5, glide=0.02, grit=1.0)
    s.ring([(622, 0.5, 0.35), (931, 0.42, 0.28), (1567, 0.26, 0.2), (2489, 0.16, 0.13)], 0.42, 0.004)
    s.knock(210, 46, 0.3, 1.3, 0.055, 0.06, 0.8)
    s.burst(160, 900, 0.17, 1.2, 0.055, 0.004)
    s.grains(26, 0.09, 0.16, 900, 4200, 0.7)
    s.air([(0.13, 0.2), (0.27, 0.14), (0.46, 0.09), (0.71, 0.05)], 0.42, 0.3, 220, 2400)
    return s.master(2.4, 0.98, 0.2, low=0.5)


def hurt(seed):
    """Your own body takes it: closer and duller than a hit you land, felt more than heard."""
    s = Take(0.4, 4400 + seed)
    s.burst(260, 1050, 0.03, 1.6)
    s.knock(300, 92, 0.075, 1.4, glide=0.02, grit=1.0)
    s.burst(1100, 2800, 0.004, 0.7)
    s.ring([(2950, 0.12, 0.09)], 0.5, 0.02)
    return s.master(2.2, 0.9, 0.05, low=0.45)


def confirm(seed):
    """You landed one: a short dry tick that sits above everything else."""
    s = Take(0.12, 4500 + seed)
    s.burst(2600, 8000, 0.002, 0.9)
    s.ring([(1865, 1.0, 0.014), (2794, 0.75, 0.012), (4699, 0.3, 0.007)], 0.8)
    s.ring([(2794, 0.6, 0.012)], 0.7, 0.026)
    return s.master(1.2, 0.7, 0.04)


def confirm_heavy(seed):
    s = Take(0.22, 4550 + seed)
    s.burst(2000, 8000, 0.003, 1.2)
    s.ring([(1244, 1.0, 0.03), (1865, 0.85, 0.026), (3136, 0.5, 0.015)], 0.9)
    s.ring([(932, 0.9, 0.04), (1397, 0.6, 0.03)], 0.8, 0.034)
    return s.master(1.5, 0.78, 0.04)


# --- Everything around them -----------------------------------------------------------------------------------

def clang(seed):
    """A block: the round stops dead on the plate."""
    s = Take(0.6, 5100 + seed)
    tune = s.vary(0.05)
    s.burst(2200, 11000, 0.0025, 1.7)
    s.ring([(742 * tune, 0.7, 0.085), (1218 * tune, 0.8, 0.11), (1987 * tune, 0.62, 0.09), (2894 * tune, 0.45, 0.07),
            (4170 * tune, 0.3, 0.045), (5630 * tune, 0.18, 0.03)], 0.62)
    s.knock(360, 150, 0.03, 0.9, grit=0.5)
    s.burst(500, 1800, 0.012, 0.9)
    return s.master(1.4, 0.85, 0.16)


def dirt(seed):
    """A round goes into the ground: a short tock and a little soil coming down."""
    s = Take(0.3, 5200 + seed)
    s.burst(1200, 5200, 0.003, 1.2)
    s.burst(380 * s.vary(0.2), 1500 * s.vary(0.2), 0.014, 1.5)
    s.knock(300 * s.vary(0.15), 130, 0.022, 0.8, glide=0.01)
    s.grains(9, 0.02, 0.05, 1400, 5000, 0.35)
    return s.master(1.4, 0.8, 0.15)


def whiz(seed):
    """A near miss: the air tears past an ear and drops in pitch as it goes."""
    s = Take(0.26, 5300 + seed)
    noise = s.rng.standard_normal(s.n)
    centre = 0.075 * s.vary(0.12)
    x = (s.t - centre) / 0.022
    hz = 1500 + 1500 * s.vary(0.1) * (0.5 - np.arctan(x) / np.pi)
    # Noise carried on a falling tone: a band that slides without any filter to sweep.
    carrier = np.sin(2 * np.pi * np.cumsum(hz) / SR)
    s.add(lowpass(noise, 520.0) * carrier * (1.0 / (1.0 + x * x)) * 6.0)
    s.add(np.sin(2 * np.pi * np.cumsum(hz * 1.5) / SR) * (1.0 / (1.0 + (x * 1.4) ** 2)) ** 1.5 * 0.12)
    out = s.master(1.3, 0.75, 0.25, 500.0)
    out[: int(0.004 * SR)] *= np.linspace(0, 1, int(0.004 * SR))[:, None]
    return out


def body_fall(seed):
    """A knocked-out fighter hits the ground."""
    s = Take(0.42, 5400 + seed)
    s.burst(300, 1300, 0.024, 1.6)
    s.knock(210 * s.vary(0.1), 78, 0.06, 1.2, grit=0.7)
    s.burst(1500, 5000, 0.004, 0.6)
    s.grains(12, 0.02, 0.07, 900, 3600, 0.4)
    s.burst(500, 2400, 0.05, 0.35, 0.03, 0.02)
    return s.master(2.0, 0.88, 0.12, low=0.4)


# name: (renderer, takes). The first take of a shot keeps the plain name.
SOUNDS = {
    "shot_carbine": (shot_carbine, 4), "shot_light": (shot_light, 4), "shot_heavy": (shot_heavy, 3),
    "shot_shotgun": (shot_shotgun, 3), "shot_sniper": (shot_sniper, 2), "shot_launcher": (shot_launcher, 3),
    "strike": (strike, 5), "strike_heavy": (strike_heavy, 4), "knockout": (knockout, 2), "hurt": (hurt, 3),
    "confirm": (confirm, 1), "confirm_heavy": (confirm_heavy, 1), "clang": (clang, 4), "dirt": (dirt, 5),
    "whiz": (whiz, 4), "body_fall": (body_fall, 3),
}


def report(name, stereo):
    mono = stereo.mean(axis=1)
    power = np.abs(np.fft.rfft(mono)) ** 2
    hz = np.fft.rfftfreq(len(mono), 1 / SR)
    share = [100 * power[(hz >= a) & (hz < b)].sum() / power.sum() for a, b in ((0, 200), (200, 1000), (1000, 5000), (5000, SR))]
    print("%-18s peak after %4.1f ms   <200 %3d%%   200-1k %3d%%   1k-5k %3d%%   >5k %3d%%" % (name, np.abs(mono).argmax() / SR * 1000, *share))


def main():
    only = sys.argv[1:]
    for name, (render, takes) in SOUNDS.items():
        if only and name not in only:
            continue
        for take in range(takes):
            file_name = name if take == 0 and (name.startswith("shot_") or takes == 1) else "%s_%d" % (name, take)
            audio = render(take)
            write_wav(audio, os.path.join(OUT_DIR, file_name + ".wav"))
            report(file_name, audio)


if __name__ == "__main__":
    main()
