"""只用瞬态、滤波噪声和振荡器合成试听稿，不采样原版素材。"""

import numpy as np
from scipy import signal

RATE = 48000
TAU = 2 * np.pi


def timeline(seconds):
    return np.arange(round(RATE * seconds)) / RATE


def unit(x):
    return x / max(1e-9, np.max(np.abs(x)))


def add(track, start, layer, gain=1):
    i = round(start * RATE)
    dest = track[i:i + len(layer)]
    dest += gain * layer[:len(dest)]


def tone(duration, hz, decay, attack=.002, bend=0):
    t = timeline(duration)
    phase = hz * t + bend * .022 * (1 - np.exp(-t / .022))
    return np.sin(TAU * phase) * (1 - np.exp(-t / attack)) * np.exp(-t / decay)


def band(rng, duration, low, high):
    sos = signal.butter(2, [low, high], 'bandpass', fs=RATE, output='sos')
    return unit(signal.sosfilt(sos, rng.standard_normal(round(RATE * duration))))


def slide(rng, duration, pitch=1, reverse=False):
    # 卡套擦过桌面，摩擦强度随速度与表面纹理变化。
    t = timeline(duration)
    x = t / duration
    envelope = np.sin(np.pi * x) ** .7 * (1.4 - x)
    if reverse:
        envelope = envelope[::-1]
    grain = np.interp(t, t[::145], rng.uniform(.35, 1.2, len(t[::145])))
    soft = band(rng, duration, 430 * pitch, 1320 * pitch)
    crisp = band(rng, duration, 2400 * pitch, 7300 * pitch)
    return unit((soft * (.8 - .5 * x) + crisp * (.35 + .65 * x)) * grain * envelope)


def tap(rng, pitch=1, weight=.4):
    # 卡边先接触，随后卡面和桌垫一起振动。
    t = timeline(.145)
    y = band(rng, .145, 1300 * pitch, 8100 * pitch) * np.exp(-t / .003)
    add(y, .002, band(rng, .12, 320, 1700) * np.exp(-timeline(.12) / .011), .75)
    for hz, amp, decay in [(154, weight, .026), (354, .27, .014), (797, .18, .008)]:
        add(y, .002, tone(.14, hz * pitch, decay, .0006, hz * .35), amp)
    return unit(y)


def paper(rng, name, length):
    y = np.zeros(round(RATE * length))
    if name == 'draw':
        add(y, 0, slide(rng, .113, 1.18), .8)
        add(y, .016, slide(rng, .041, .8), .45)
        add(y, .087, tap(rng, 1.46, .07), .42)
    elif name == 'shuffle':
        for start in (0, .212):
            add(y, start, slide(rng, .201, .84, True), .44)
            for i in range(13):
                at = start + .011 + i * .013 + rng.uniform(-.004, .004)
                add(y, at, tap(rng, rng.uniform(.95, 1.65), .09), rng.uniform(.29, .78))
        add(y, .431, tap(rng, .9, .52))
        add(y, .442, tap(rng, 1.21), .37)
    elif name == 'set':
        add(y, 0, tap(rng, .93, .66))
        add(y, .006, tap(rng, 1.2), .44)
        add(y, .015, slide(rng, .052), .23)
    elif name == 'flip':
        add(y, 0, tap(rng, 1.5, .09), .52)
        add(y, .007, slide(rng, .108, .67, True), .51)
        add(y, .103, tap(rng, 1.12, .38))
        add(y, .116, tap(rng, 1.37), .28)
    elif name in ('summon', 'specialsummon'):
        special = name == 'specialsummon'
        hit = .116 if special else .032
        add(y, 0, slide(rng, hit + .015, .62, True), .52)
        if special:
            add(y, .025, slide(rng, .091, 1.14, True), .43)
        add(y, hit, tap(rng, .89 if special else 1, .84))
        add(y, hit + .009, tap(rng, 1.08), .4)
        add(y, hit, tone(.31, 82 if special else 116, .063, .002, 123), .53)
    elif name == 'activate':
        add(y, 0, slide(rng, .062, 1.21, True), .53)
        add(y, .042, tap(rng, 1.38, .17))
        add(y, .049, tone(.12, 834, .02, .001, -255), .22)
    elif name == 'negate':
        for at, pitch in [(0, 1.16), (.061, .72)]:
            add(y, at, tap(rng, pitch, .53))
            add(y, at, slide(rng, .052, pitch * .8), .38)
        add(y, .061, tone(.19, 128, .034, .001, 282), .33)
    elif name == 'question':
        for at, hz in [(0, 545), (.093, 726)]:
            add(y, at, tap(rng, 1.12, .09), .29)
            add(y, at, tone(.2, hz, .037, .002, 23), .52)
    else:
        raise ValueError(name)
    return unit(y)


def chime(hz, decay, attack=.004):
    y = np.zeros(round(RATE * decay * 6))
    for ratio, amp in [(1, 1), (2.004, .24), (3.013, .105), (4.76, .043)]:
        add(y, 0, tone(len(y) / RATE, hz * ratio, decay / ratio**.5, attack), amp)
    return unit(y)


def astral(rng, name, dry):
    y = dry.copy()
    # 动作保留同一层实体声，星海主题只在少数事件突出音高。
    if name == 'draw':
        add(y, .032, chime(1174.7, .032), .072)
    elif name == 'shuffle':
        for i, hz in enumerate([587.3, 880, 1174.7]):
            add(y, .013 + .211 * i, chime(hz, .041), .082)
    elif name == 'set':
        add(y, 0, tone(.16, 146.83, .032, .001, 62), .26)
        add(y, .004, chime(440, .022), .105)
    elif name == 'flip':
        add(y, .014, chime(880, .038), .095)
        add(y, .103, chime(1318.5, .043), .15)
    elif name == 'summon':
        add(y, .032, chime(293.66, .063), .27)
        add(y, .044, chime(440, .068), .19)
    elif name == 'specialsummon':
        t = timeline(.125)
        swell = (t / .125)**2 * np.minimum(1, (.125 - t) / .009)
        add(y, 0, np.sin(TAU * (165 * t + 1130 * t**2)) * swell, .24)
        for i, hz in enumerate([293.66, 440, 587.33, 880, 1318.51]):
            add(y, .116 + i * .023, chime(hz, .112 - i * .009, .009), .29 - i * .042)
        add(y, .114, band(rng, .42, 900, 5600) * np.exp(-timeline(.42) / .09), .29)
    elif name == 'activate':
        add(y, .032, chime(880, .085), .4)
        add(y, .069, chime(1318.51, .077), .24)
        add(y, .093, chime(1760, .051), .095)
    elif name == 'negate':
        t = timeline(.084)
        add(y, 0, np.sin(TAU * (880 * t - 3990 * t**2)) * np.sin(np.pi * t / .084), .25)
        add(y, .06, tone(.23, 98, .052, .002, 97), .38)
        for i in range(6):
            add(y, .067 + i * .012, chime(rng.uniform(1500, 3300), .018), .096 - i * .012)
    elif name == 'question':
        y *= .23
        add(y, 0, chime(587.33, .055, .008), .48)
        add(y, .093, chime(880, .073, .008), .39)
    return y


def render(index, name, duration):
    rng = np.random.default_rng(1224 + index)
    dry = paper(rng, name, duration)
    for y in [dry, astral(rng, name, dry)]:
        y[:24] *= np.linspace(0, 1, 24)
        y[-960:] *= np.linspace(1, 0, 960)
        yield y
