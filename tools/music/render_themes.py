"""Renders the fight music: one theme per world, each in three layers that play in lockstep.

python tools/music/render_themes.py [world | layer ...]

    calm   always there: the pulse under a duel in which nobody has fired yet
    drive  comes in with the first shots: drums and a bass with teeth
    edge   match point or somebody nearly down: the riff on top

AudioDirector plays the three as one AudioStreamSynchronized and only moves their volumes, so a layer always
enters in time. That is why every layer of a world must have exactly the same length.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from synth import SR, bandpass, highpass, lowpass, make_seamless, note_hz, pan, place, reverb, write_ogg

OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio", "music")
BARS = 32
LAYERS = ("calm", "drive", "edge")
LOUDNESS = {"calm": -25.0, "drive": -21.5, "edge": -24.5}

# scale: semitones above the root. chords: scale steps, one per two bars over sixteen bars.
# riff: sixteenths of two bars as (step, scale degree, accent). kick: sixteenths of a bar.
WORLDS = {
    # Verdant: a run through the woods. Light on its feet, plucked.
    "verdant": {"bpm": 124.0, "root": "D2", "scale": (0, 2, 3, 5, 7, 9, 10), "chords": (0, 0, 5, 6, 0, 0, 3, 4),
                "kick": (0, 6, 8, 14), "tone": "pluck", "seed": 11,
                "riff": ((0, 0, 1), (3, 2, .7), (6, 4, .9), (10, 3, .7), (12, 2, .8), (16, 0, 1), (19, 4, .7), (22, 6, 1), (26, 4, .7), (28, 3, .8), (30, 2, .7))},
    # Tidewater: storm at night. A rolling six-eight feel over a straight kick.
    "tidewater": {"bpm": 128.0, "root": "B1", "scale": (0, 2, 3, 5, 7, 8, 10), "chords": (0, 0, 5, 5, 3, 3, 4, 4),
                  "kick": (0, 4, 8, 12), "tone": "horn", "seed": 23,
                  "riff": ((0, 0, 1), (6, 4, .9), (12, 5, .8), (16, 4, 1), (22, 2, .8), (28, 1, .8))},
    # Rimefall: cold and exact. Glass on top, a lot of space.
    "rimefall": {"bpm": 120.0, "root": "F#2", "scale": (0, 2, 3, 5, 7, 8, 10), "chords": (0, 0, 2, 2, 5, 5, 6, 6),
                 "kick": (0, 7, 10), "tone": "glass", "seed": 37,
                 "riff": ((0, 4, 1), (2, 7, .7), (5, 6, .8), (8, 4, .9), (11, 2, .7), (14, 3, .7), (16, 4, 1), (18, 8, .8), (21, 7, .8), (24, 6, .9), (27, 4, .7))},
    # Mars: heavy machinery under a red sky. Slow, low, flat second.
    "mars": {"bpm": 112.0, "root": "E2", "scale": (0, 1, 3, 5, 7, 8, 10), "chords": (0, 0, 1, 0, 0, 0, 5, 1),
             "kick": (0, 3, 8, 11), "tone": "reed", "seed": 51,
             "riff": ((0, 0, 1), (2, 0, .7), (4, 1, .9), (8, 0, .8), (11, 4, .8), (16, 0, 1), (18, 0, .7), (20, 1, .9), (24, 4, 1), (26, 3, .8), (28, 1, .9))},
}


class Theme:
    def __init__(self, name, seconds):
        self.world = WORLDS[name]
        self.rng = np.random.default_rng(self.world["seed"])
        self.step = 60.0 / self.world["bpm"] / 4.0
        self.total = int(round(seconds * SR))
        self.bars = int(round(seconds / (self.step * 16)))
        self.root = note_hz(self.world["root"])
        self.cache = {}

    def track(self):
        return np.zeros(self.total)

    def at(self, bar, sixteenth=0.0):
        return int((bar * 16 + sixteenth) * self.step * SR)

    def hz(self, degree, octave=0):
        scale = self.world["scale"]
        return self.root * 2.0 ** (octave + degree // 7 + scale[degree % 7] / 12.0)

    def chord_degree(self, bar):
        return self.world["chords"][(bar // 2) % 8]

    def made(self, key, build):
        """Every note is only ever synthesized once."""
        if key not in self.cache:
            self.cache[key] = build()
        return self.cache[key]

    def noise(self, seconds):
        return self.rng.standard_normal(int(seconds * SR))

    # --- Drums ---

    def kick(self):
        t = np.arange(int(0.34 * SR)) / SR
        phase = 2 * np.pi * np.cumsum(48 + 190 * np.exp(-t / 0.018)) / SR
        body = np.tanh(np.sin(phase) * 2.2) * np.exp(-t / 0.1)
        return body + bandpass(self.noise(0.34), 1400, 5200) * np.exp(-t / 0.004) * 0.9

    def snare(self):
        t = np.arange(int(0.3 * SR)) / SR
        tone = np.sin(2 * np.pi * np.cumsum(190 + 130 * np.exp(-t / 0.012)) / SR) * np.exp(-t / 0.055)
        snap = bandpass(self.noise(0.3), 1300, 7800)
        return np.tanh(tone * 1.1 + snap * (np.exp(-t / 0.012) * 1.5 + np.exp(-t / 0.085) * 0.7))

    def hat(self, tau):
        t = np.arange(int(tau * 7 * SR)) / SR
        return highpass(self.noise(tau * 7), 6500, 3) * np.exp(-t / tau) * 0.6

    def tick(self):
        t = np.arange(int(0.05 * SR)) / SR
        return np.sin(2 * np.pi * 1650 * t) * np.exp(-t / 0.006) + bandpass(self.noise(0.05), 2400, 6500) * np.exp(-t / 0.004) * 0.8

    def tom(self, hz):
        t = np.arange(int(0.4 * SR)) / SR
        phase = 2 * np.pi * np.cumsum(hz * (1 + 0.8 * np.exp(-t / 0.03))) / SR
        return np.tanh(np.sin(phase) * 1.8) * np.exp(-t / 0.12) + bandpass(self.noise(0.4), 600, 2600) * np.exp(-t / 0.01) * 0.5

    # --- Notes ---

    def harmonics(self, hz, t, falloff, bright, decay, detune=0.0):
        """Additive saw: overtones above `bright` Hz fade out with `decay`, like a filter closing."""
        out = np.zeros(len(t))
        count = min(28, int(9000 / hz))
        for voice in ((-detune, detune) if detune else (0.0,)):
            for k in range(1, count + 1):
                f = hz * k * (1 + voice)
                level = k ** -falloff / (1.0 + (f / bright) ** 2)
                out += level * np.sin(2 * np.pi * f * t + 1.7 * k) * np.exp(-t * (f / bright) / decay)
        return out

    def bass(self, hz, steps, teeth):
        def build():
            t = np.arange(int(steps * self.step * SR)) / SR
            raw = self.harmonics(hz, t, 0.9, 900.0 + 1500.0 * teeth, 0.35, 0.003) + 0.5 * np.sin(2 * np.pi * hz * t)
            gate = np.clip(t / 0.003, 0, 1) * np.clip((t[-1] - t) / 0.012, 0, 1) * np.exp(-t / 0.4)
            return np.tanh(raw * (0.9 + 1.6 * teeth)) * gate
        return self.made(("bass", round(hz, 2), steps, teeth), build)

    def lead(self, hz, accent):
        def build():
            tone = self.world["tone"]
            t = np.arange(int(0.9 * SR)) / SR
            attack = np.clip(t / 0.002, 0, 1)
            if tone == "glass":
                out = sum(g * np.sin(2 * np.pi * hz * m * t) * np.exp(-t / d) for m, g, d in ((1, 1, .3), (2.76, .5, .12), (5.4, .28, .06), (2, .35, .22)))
            elif tone == "horn":
                attack = np.clip(t / 0.025, 0, 1)
                out = self.harmonics(hz, t, 1.0, 1700.0, 0.8, 0.004) * np.exp(-t / 0.35)
            elif tone == "reed":
                out = np.tanh(self.harmonics(hz, t, 0.7, 2300.0, 0.4, 0.006) * 2.2) * np.exp(-t / 0.16)
            else:
                out = self.harmonics(hz, t, 1.0, 2800.0, 0.14, 0.002) * np.exp(-t / 0.2)
            return out * attack
        return self.made(("lead", round(hz, 2)), build) * accent

    def pad(self, degree, octave, seconds):
        def build():
            t = np.arange(int(seconds * SR)) / SR
            out = np.zeros(len(t))
            for i, step in enumerate((0, 2, 4, 6)):
                f = self.hz(degree + step, octave)
                sway = 1 + 0.0016 * np.sin(2 * np.pi * (0.13 + 0.05 * i) * t + i)
                for k in range(1, 9):
                    out += np.sin(2 * np.pi * np.cumsum(f * k * sway) / SR + i * k) / k ** 1.5
            shape = np.clip(t / 0.9, 0, 1) * np.clip((t[-1] - t) / 0.9, 0, 1)
            return out * shape * 0.25
        return self.made(("pad", degree, octave), build)

    def pumped(self, x, hits, depth):
        """Makes room for the kick."""
        env = np.ones(self.total)
        n = int(0.2 * SR)
        dip = 1 - depth * np.exp(-np.arange(n) / (0.07 * SR))
        for hit in hits:
            end = min(hit + n, self.total)
            if end > hit:
                env[hit:end] = np.minimum(env[hit:end], dip[: end - hit])
        return x * env


# --- Layers -------------------------------------------------------------------------------------------------

def calm(theme):
    """Waiting for the first shot: a muted pulse, a clock and air."""
    pulse, clock, air = theme.track(), theme.track(), theme.track()
    tick = theme.tick()
    for bar in range(theme.bars):
        degree = theme.chord_degree(bar)
        section = bar % BARS
        for i in range(0, 16, 2):
            if (i, section % 4) in ((14, 1), (12, 3), (14, 3)):
                continue
            place(pulse, theme.bass(theme.hz(degree, 1), 1.6, 0.0) * (0.95 if i % 8 == 0 else 0.55), theme.at(bar, i))
        for i in (4, 12) if section % 8 < 6 else (4, 7, 12, 15):
            place(clock, tick * (0.5 if i in (4, 12) else 0.28), theme.at(bar, i))
        if bar % 2 == 0:
            place(air, theme.pad(degree, 1, theme.step * 32 + 0.9), theme.at(bar))
        if section % 8 == 7:
            for i, step in enumerate((4, 2)):
                place(air, theme.lead(theme.hz(degree + step, 2), 0.35), theme.at(bar, 8 + i * 3))
    return pan(lowpass(pulse, 1500), 0.0) * 0.8 + reverb(clock, 0.3, 0.8, 5000) * 0.5 + reverb(air, 0.5, 2.6, 4200) * 0.6


def drive(theme):
    """The fight is on."""
    drums, low, room = theme.track(), theme.track(), theme.track()
    kicks = []
    closed, opened = [theme.hat(0.014) for _ in range(4)], theme.hat(0.07)
    kick, snares = theme.kick(), [theme.snare() for _ in range(3)]
    for bar in range(theme.bars):
        section = bar % BARS
        degree = theme.chord_degree(bar)
        # Every sixteen bars the drums step back for two bars and come in again with a fill.
        breath = section % 16 in (12, 13)
        fill = section % 16 == 15 or section % 16 == 7
        for i in ((0,) if breath else theme.world["kick"]):
            place(drums, kick, theme.at(bar, i))
            kicks.append(theme.at(bar, i))
        for i in (4, 12):
            if not breath:
                place(drums, snares[(bar + i) % 3] * 1.1, theme.at(bar, i))
                place(room, snares[bar % 3] * 0.3, theme.at(bar, i))
        for i in range(16):
            accent = (0.5, 0.2, 0.36, 0.22)[i % 4] * (0.6 if breath else 1.0)
            place(drums, closed[(i * 7 + bar) % 4] * accent, theme.at(bar, i))
        if section % 2 == 1 and not breath:
            place(drums, opened * 0.32, theme.at(bar, 14))
        if fill:
            for i, hz in zip((8, 10, 11, 12, 13, 14, 15), (210, 210, 160, 160, 125, 125, 95)):
                place(drums, theme.tom(hz) * (0.4 + 0.03 * i), theme.at(bar, i))
        line = ((0, 0, 1.6), (3, 0, .9), (4, 0, 1.6), (6, 7, .9), (8, 0, 1.6), (11, 0, .9), (12, 4, 1.6), (14, 7, .9), (15, 0, .9))
        for i, step, length in line:
            if breath and i > 8:
                continue
            place(low, theme.bass(theme.hz(degree + step, 0), length, 1.0) * (1.0 if i % 4 == 0 else 0.75), theme.at(bar, i))
    low = theme.pumped(low, kicks, 0.65)
    # What sits below 150 Hz eats the headroom of the shots and is lost on small speakers.
    low = low - lowpass(low, 150.0) * 0.75
    drums = drums - lowpass(drums, 120.0) * 0.5
    return pan(np.tanh(drums * 1.3), 0.0) * 0.95 + pan(low, 0.0) * 0.62 + reverb(room, 0.8, 0.7, 5200) * 0.6


def edge(theme):
    """One of the two is about to go down."""
    riff, answer, perc = theme.track(), theme.track(), theme.track()
    shaker = theme.hat(0.009)
    for bar in range(0, theme.bars, 2):
        section = bar % BARS
        degree = theme.chord_degree(bar)
        lift = 1 if section % 16 >= 8 else 0
        for step, note, accent in theme.world["riff"]:
            hz = theme.hz(degree + note, 2)
            place(riff, theme.lead(hz, accent), theme.at(bar, step))
            if lift and accent >= 0.9:
                place(answer, theme.lead(hz * 2, accent * 0.4), theme.at(bar, step))
        for beat in range(0, 32, 8):
            for octave, level in ((1, 0.8), (2, 0.5)):
                place(answer, theme.lead(theme.hz(degree + (4 if beat in (8, 24) else 0), octave), level * 0.55), theme.at(bar, beat + 2))
        for i in range(32):
            if i % 4 != 0:
                place(perc, shaker * (0.5 if i % 4 == 2 else 0.3), theme.at(bar, i))
        for i in (3, 10, 19, 26, 29):
            place(perc, theme.tick() * 0.4, theme.at(bar, i))
    echo = np.zeros(theme.total)
    for tap, gain in ((3, 0.34), (6, 0.16), (9, 0.07)):
        d = int(tap * theme.step * SR)
        echo[d:] += riff[: theme.total - d] * gain
    stereo = reverb(riff, 0.22, 1.3, 5200) * np.array([1.0, 0.86]) + reverb(answer, 0.3, 1.6, 5200) * np.array([0.8, 1.0])
    return stereo + np.stack([echo * 0.5, echo], axis=1) + pan(perc, 0.15) * 0.6


def render(name, layers):
    step = 60.0 / WORLDS[name]["bpm"] / 4.0
    seconds = round(BARS * 16 * step * SR) / SR
    for layer in layers:
        audio = make_seamless(lambda length: highpass({"calm": calm, "drive": drive, "edge": edge}[layer](Theme(name, length)).T, 32).T, seconds)
        gain = 10 ** (LOUDNESS[layer] / 20) / np.sqrt(np.mean(audio ** 2))
        audio *= gain
        # Only the drum peaks are rounded off; the level between the layers stays as set above.
        audio = np.where(np.abs(audio) > 0.5, np.sign(audio) * (0.5 + 0.35 * np.tanh((np.abs(audio) - 0.5) / 0.35)), audio)
        write_ogg(audio, os.path.join(OUT_DIR, "fight_%s_%s.ogg" % (name, layer)), 5)
        mono = audio.mean(axis=1)
        power = np.abs(np.fft.rfft(mono)) ** 2
        hz = np.fft.rfftfreq(len(mono), 1 / SR)
        share = [100 * power[(hz >= a) & (hz < b)].sum() / power.sum() for a, b in ((0, 200), (200, 1000), (1000, 5000), (5000, SR))]
        print("%-10s %-6s %6.2f s  %d samples  peak %.2f   <200 %2d%%  200-1k %2d%%  1k-5k %2d%%  >5k %2d%%" % (name, layer, seconds, len(audio), np.abs(audio).max(), *share), flush=True)


if __name__ == "__main__":
    chosen = sys.argv[1:]
    for world in [w for w in WORLDS if w in chosen] or WORLDS:
        render(world, [l for l in LAYERS if l in chosen] or LAYERS)
