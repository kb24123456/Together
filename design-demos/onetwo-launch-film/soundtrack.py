"""Original deterministic 25-second score; no external recordings or samples."""
from pathlib import Path
import wave
import numpy as np

SR, DURATION = 48000, 25
mix = np.zeros((SR * DURATION, 2), dtype=np.float64)
rng = np.random.default_rng(41026)

def add(signal, start, gain=1.0, pan=0.0):
    index = int(start * SR)
    if index < 0:
        signal = signal[-index:]
        index = 0
    count = min(len(signal), len(mix) - index)
    if count <= 0:
        return
    mono = signal[:count] * gain
    mix[index:index+count, 0] += mono * np.sqrt((1 - pan) / 2)
    mix[index:index+count, 1] += mono * np.sqrt((1 + pan) / 2)

def freq(note):
    return 440 * 2 ** ((note - 69) / 12)

def piano(note, duration=2.6):
    t = np.arange(int(duration * SR)) / SR
    f = freq(note)
    tone = sum(weight * np.sin(2*np.pi*f*ratio*t) * np.exp(-t*decay)
               for ratio, weight, decay in [(1, 1, 1.9), (2.001, .28, 3.5), (3.998, .055, 5)])
    return tone * (1 - np.exp(-t*240)) * np.minimum(1, (duration-t)*8)

def pad(notes, duration=3.8):
    t = np.arange(int(duration*SR)) / SR
    env = np.minimum(1, t/.55) * np.minimum(1, (duration-t)/1.4)
    return env * sum(np.sin(2*np.pi*freq(n)*t) + .2*np.sin(2*np.pi*freq(n)*1.003*t) for n in notes) / len(notes)

# 96 BPM. Forty beats; ten bars. Warm major-nine harmony and sparse pulse.
beat = 60 / 96
chords = [[50,57,60,65,69], [46,53,57,60,65], [53,60,64,67,69], [48,55,60,62,67]]
for bar in range(9):
    start = bar * 4 * beat
    chord = chords[bar % 4]
    add(pad(chord), start, .105, -.16 if bar % 2 else .16)
    for offset, pos in [(0, 2), (1.5, 4), (2.5, 3)]:
        note = chord[pos] + (12 if bar > 0 else 0)
        attack = piano(note)
        when = start + offset * beat
        add(attack, when, .082, -.25 if pos % 2 else .25)
        add(attack, when + .185, .025, .5)
        add(attack, when + .37, .014, -.5)
    if 1 <= bar <= 7:
        for offset in [0, 2]:
            t = np.arange(int(.18 * SR)) / SR
            phase = 2*np.pi*(43*t + 4*(1-np.exp(-t*35)))
            add(np.sin(phase)*np.exp(-t*25)*(1-np.exp(-t*700)), start+offset*beat, .11)
        for offset in [1, 3]:
            t = np.arange(int(.085 * SR)) / SR
            add(np.sin(2*np.pi*1320*t)*np.exp(-t*70)*(1-np.exp(-t*500)), start+offset*beat, .024, .3)

def swoosh(at, duration=.6, gain=.055):
    t = np.arange(int(duration * SR)) / SR
    noise = rng.normal(0, 1, len(t))
    softened = np.convolve(noise, np.ones(22)/22, mode='same')
    add(softened * np.sin(np.pi*t/duration)**2, at, gain, -.2)

for at in [2.35, 7.65, 12.95, 18.05, 21.3]:
    swoosh(at)
for at, note in [(3.0, 77), (8.72, 74), (13.45, 79), (20.25, 81)]:
    add(piano(note, 1.1), at, .065, .2)

# The landing resolves to F major, with a short tactile click and soft bell tail.
t = np.arange(int(.035 * SR)) / SR
add(rng.normal(0, 1, len(t))*np.exp(-t*180)*(1-np.exp(-t*1000)), 20.23, .035)
for i, note in enumerate([53, 60, 65, 69, 72]):
    add(piano(note, 3.0), 21.85 + i*.025, .055, (i-2)*.18)
add(pad([53, 60, 65, 69], 3.1), 21.88, .075)

global_time = np.arange(len(mix)) / SR
fade = np.minimum(1, global_time/.3) * np.minimum(1, (DURATION-global_time)/1.35)
mix *= fade[:, None]
mix = np.tanh(mix * 1.2)
mix *= .79 / max(np.max(np.abs(mix)), .79)
output = Path(__file__).parent/'assets/soundtrack.wav'
with wave.open(str(output), 'wb') as wav:
    wav.setnchannels(2)
    wav.setsampwidth(2)
    wav.setframerate(SR)
    wav.writeframes((mix*32767).astype('<i2').tobytes())
print(f'Original score: {DURATION}s, stereo {SR}Hz, peak {np.max(np.abs(mix)):.3f}')
