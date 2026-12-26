"""Render the original, movie-only score. No samples, network or playback."""
import sys
import wave
import numpy as np

duet = sys.argv[2:] == ['duet']
rate, seconds = 48000, 12.8 if duet else 33
mix = np.zeros((round(rate * seconds), 2))
rng = np.random.default_rng(213)
tau = np.pi * 2


def clock(duration):
    return np.arange(round(duration * rate)) / rate


def add(at, mono, pan):
    start = int(round(at * rate))
    stop = min(len(mix), start + len(mono))
    angle = np.clip(1 + pan, 0, 2) * np.pi / 4
    stereo = np.column_stack((mono * np.cos(angle), mono * np.sin(angle)))
    mix[start:stop] += stereo[:stop-start]


def key(at, pitch, volume=.20, sustain=.2, pan=0., glass=False, bend=0.):
    """Damped felt keys or small bells, specified by MIDI note number."""
    t = clock(7 * sustain)
    phase = tau * 440 * 2**((pitch - 69) / 12) * t
    phase *= 1 + bend * t / (t + .135)
    tone = np.sin(phase) + .28 * np.sin(phase * 2.006) * np.exp(-1.4 * t / sustain)
    if glass:
        tone += .18 * np.sin(phase * 3.022) * np.exp(-.95 * t / sustain)
        tone += .21 * np.sin(phase * .997)
    else:
        tone += .22 * np.sin(phase * 3.91) * np.exp(-t * 49)
        tone += .18 * np.sin(phase * 1.001 + .4)
    env = np.exp(-t / sustain) * (1 - np.exp(-t / (.007 if glass else .003)))
    add(at, volume * env * tone, pan)


def ripple(at, lo, hi, span, volume=.20, pan=0.):
    t = clock(span)
    u = t / span
    phase = tau * (lo * t + (hi-lo) * t * u / 2)
    tone = np.sin(phase) + .15 * np.sin(phase * 2.014)
    add(at, volume * tone * np.sin(np.pi * u)**1.7, pan)


def air(at, duration, volume=.035, pan=0., side=None, tone=850):
    t = clock(duration)
    u = t / duration
    spectrum = np.fft.rfft(rng.normal(size=len(t)))
    bins = np.fft.rfftfreq(len(t), 1 / rate)
    spectrum *= np.exp(-1.9 * (bins / tone - 1)**2) * np.minimum(1, bins / 200)
    rustle = np.fft.irfft(spectrum, len(t))
    env = np.sin(np.pi * u)**1.6
    if side is not None:
        pan = pan + (side - pan) * u
    add(at, .61 * volume * rustle / np.std(rustle) * env, pan)


def pair(at, a=74, b=81, volume=.16, step=.18, pan=0.):
    key(at, a, volume, .17, pan)
    key(at+step, b, volume*.86, .29, pan, True)


def theatre():
    # The greeting has two knocks. Their pitches return when the star answers.
    key(.19, 62, .105, .25, -.21)
    for time, pitch, x in [(.936, 74, -.33), (1.441, 81, .33)]:
        key(time, pitch-24, .31, .065, x)
        key(time+.012, pitch, .135, .155, x, True)
        air(time-.007, .037, .057, x, tone=1720)
    key(2.09, 57, .10)
    pair(2.32, 74, 78, .175)
    pair(2.80, 76, 74, .134, .24, .3)

    # Cassette rhythm. A displaced ear cup drops in pitch and one beat is silent.
    g = 3.8
    air(g+.17, .35, .026, -.1)
    key(g+.47, 57, .16, .13)
    for i, pitch in enumerate([74, 78, 81, 83, 81, 78, None, 71, 74, 78]):
        if pitch is None:
            continue
        time = g+.80+.36*i
        x = .27 if i % 2 else -.27
        key(time, pitch, .224, .119, x, bend=-.32 if i == 5 else 0)
        key(time, [50, 57, 47, 54][i % 4], .205, .127)
        air(time-.012, .053, .029, x, tone=2440)
        if i not in [5, 9]:
            key(time+.18, 69 if i % 2 else 66, .082, .062, -x)
    ripple(g+2.63, 560, 202, .196, .13, .41)
    key(g+3.215, 69, .104, .056, .42)
    key(g+4.19, 81, .14, .218, .15, True)

    # Paper is audible as it changes direction. The crease becomes a salute.
    p = 8.6
    air(p+.10, .33, .022, -.4, tone=1420)
    key(p+.46, 59, .145, .14, -.3)
    air(p+.636, .64, .046, -.55, .6)
    pair(p+.75, 71, 76, .162, .166, -.1)
    key(p+1.18, 81, .113, .29, .4, True)
    air(p+1.27, .82, .021, .61, -.55, 610)
    key(p+1.95, 78, .126, .16, -.49)
    ripple(p+2.28, 284, 142, .149, .18)
    key(p+2.34, 62, .221, .096)
    pair(p+2.71, 81, 86, .112, .12, .3)
    air(p+3.44, .516, .042, -.1, .54, 1230)
    key(p+3.58, 69, .17, .25, .23)

    # Three named drops. The last one grows into a flower.
    g = 12.8
    for time, pitch, x in [(.52, 74, -.2), (.85, 78, .1), (3.8, 69, 0.)]:
        ripple(g+time-.02, 441, 1130, .062, .159, x)
        key(g+time, pitch, .149, .185, x, True)
    air(g+.97, .37, .045, .29, tone=1430)
    key(g+1.305, 55, .195, .21)
    for i, pitch in enumerate([79, 81, 83, 78, 76, 71, 74, 69, 76, 78]):
        key(g+1.35+i*.151, pitch, .073, .074, .6*np.cos(i*2.5), True)
    air(g+2.875, .358, .029, .18, tone=1360)
    key(g+3.17, 62, .111, .142)
    key(g+3.80, 50, .169, .305)
    for t, note in [(4.32, 62), (4.58, 66), (4.87, 69)]:
        key(g+t, note, .155, .164, .22 if note == 66 else -.22, bend=.035)
    for i, note in enumerate([62, 74, 78, 81, 86]):
        key(g+5.285+.068*i, note, .17-.015*i, .327, (i-2)*.17, True)
    key(g+5.78, 55, .139, .34)
    key(g+6.17, 71, .149, .263, .22)

    # Butterfly, two false starts, then a soft sneeze and the palm landing.
    for i in range(10):
        air(g+6.78+.21*i, .134, .009, .58-.115*i, tone=1170)
    for time, pitch in [(6.83, 81), (7.48, 78), (7.89, 76), (8.22, 71), (8.71, 69)]:
        key(g+time, pitch, .116, .19, .28 if time < 7.5 else -.32, True)
    for time in [8.98, 9.31]:
        air(g+time, .205, .025, tone=690)
        ripple(g+time, 270, 351, .168, .062)
    air(g+9.72, .33, .059, 0., -.5, 940)
    ripple(g+9.76, 435, 151, .191, .181)
    key(g+9.85, 54, .175, .098)
    key(g+10.16, 66, .128, .16, -.43)
    pair(g+10.6, 74, 81, .146, .18, -.42)
    air(g+11.16, .42, .018, -.37, -.64)

    # Peek and heartbeat. Short low notes leave space for the upward flourish.
    h = 24.6
    key(h+.21, 71, .134, .116)
    air(h+.24, .28, .03, tone=580)
    key(h+.451, 59, .166, .14)
    pair(h+.82, 76, 78, .104, .13, .31)
    key(h+1.39, 59, .111, .13)
    pair(h+1.74, 66, 74, .163, .135)
    for t, vol in [(2.15, .236), (2.39, .188)]:
        ripple(h+t-.025, 191, 94, .103, vol)
        key(h+t, 57, vol*.62, .076)
    air(h+2.67, .42, .019, 0., .4)
    for i, n in enumerate([66, 69, 74, 81]):
        key(h+2.72+i*.104, n, .108, .232, .13*i, True)

    # The star answers the opening greeting from the other side of the glass.
    v = 28.2
    for t, note, x in [(.31, 74, .5), (1.37, 81, -.51)]:
        key(v+t, note, .188, .221, x, True)
        key(v+t+.095, note+12, .064, .16, x, True)
        key(v+t+.375, note-12, .131, .131, x*.5)
    air(v+1.72, .445, .023, -.45, .04)
    key(v+2.07, 69, .155, .16)
    key(v+2.25, 50, .244, .124)
    ripple(v+2.31, 358, 671, .212, .157)
    pair(v+2.45, 78, 81, .115, .075, .26)
    air(v+2.56, .418, .021, .39, .04)
    key(v+2.97, 57, .191, .144)
    for i, n in enumerate([50, 57, 62, 66, 69, 74, 81]):
        key(v+3.29+.082*i, n, .143-.008*i, .41, -.27+.09*i, i>3)
    key(v+4.14, 86, .067, .225, .19, True)
    for i, note in enumerate([50, 57, 66, 69]):
        t = clock(1.83)
        phase = tau * 440 * 2**((note - 69) / 12) * t
        velvet = (np.sin(phase) + .64*np.sin(phase*1.004)) * np.sin(np.pi*t/1.83)**1.54
        add(v+2.97, .033*velvet, .17*i-.34)

def mirror():
    # Duet for a felt key on the left and its glass echo on the right.
    def answer(t, note, delay=0, level=.18, span=.153):
        key(t, note, level, span, -.48)
        key(t+delay, note+7, level*.76, span*1.1, .48, True)

    answer(.36, 62)
    answer(.77, 69, .006, .115)
    answer(1.12, 74)
    answer(1.41, 78, 0, .125)
    answer(1.64, 74, .01, .143)
    # One notices that the other is lagging.
    answer(2.155, 59, .45)
    answer(2.463, 71, .45, .12)
    answer(2.813, 66, .45, .088)
    key(3.135, 74, .136, .135, -.5)
    key(3.505, 69, .166, .096, .49, True)
    ripple(3.72, 338, 236, .195, .111, -.55)
    key(4.06, 78, .084, .17, .6, True)
    # Turn away, pretend to be asleep, then dare to look.
    air(4.26, .367, .043, -.17, -.65, 730)
    key(4.54, 55, .22, .188, -.48)
    key(4.924, 62, .148, .254, .48, True)
    key(5.357, 69, .109, .136, -.49)
    key(5.603, 76, .094, .134, .49, True)
    key(5.99, 55, .138, .124, -.5)
    ripple(6.095, 297, 443, .16, .118)
    answer(6.23, 71, .023, .136)
    for i, note in enumerate([78, 74, 81, 78, 76, 74]):
        key(6.61+i*.14, note, .146, .103, .46*(-1)**i, i%2==0)
    key(7.69, 76, .135, .166, .42, True)
    key(8.127, 69, .158, .144, -.45)
    air(8.36, .381, .042, -.48, 0., 653)
    # Both hands land on a single downbeat. The two timbres trade places.
    key(8.733, 50, .287, .202)
    key(8.745, 62, .186, .175)
    air(8.718, .05, .038, tone=1490)
    for i, n in enumerate([66, 69, 74, 78, 81, 86]):
        key(8.753+i*.089, n, .129, .32, (.6-.22*i), True)
    air(8.801, .862, .033, .61, -.63, 620)
    key(9.76, 71, .146, .178, .52)
    key(10.027, 78, .121, .196, -.52, True)
    key(10.357, 81, .137, .275, .44)
    key(10.503, 86, .106, .268, -.44, True)
    for i, n in enumerate([50, 57, 62, 66, 69, 74]):
        key(10.96+i*.093, n, .147-.013*i, .467, .34-.135*i, i>2)
    pair(11.78, 81, 86, .082, .18)


if duet:
    mirror()
else:
    theatre()

# Two tiny room reflections and a low, click-free ending.
dry = mix.copy()
for delay, amount in [(.042, .102), (.078, .068), (.143, .043), (.213, .027)]:
    shift = round(delay * rate)
    mix[shift:] += dry[:-shift, ::-1] * amount
mix[-rate//2:] *= np.cos(np.linspace(0, np.pi/2, rate//2))[:, None]**2
mix = np.tanh(2.55 * mix)
mix *= .535 / np.max(np.abs(mix))
with wave.open(sys.argv[1], 'wb') as out:
    out.setparams((2, 2, rate, len(mix), 'NONE', 'PCM'))
    out.writeframes(np.rint(32767*mix).astype('<i2').tobytes())
