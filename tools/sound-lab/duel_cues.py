"""第三轮音效。时间单位为毫秒，所有场景共用同一套录音与效果音。"""

from functools import lru_cache

import numpy as np
from scipy import signal

from samples import RATE, decode


def frame(ms):
    return round(ms * RATE / 1000)


def edge(y, attack=2, release=18):
    y = y.copy()
    a = min(frame(attack), len(y) // 2)
    b = min(frame(release), len(y) // 2)
    y[:a] *= np.sin(np.linspace(0, np.pi / 2, a))**2
    y[-b:] *= np.cos(np.linspace(0, np.pi / 2, b))**2
    return y


def strength(y):
    # 先匹配各层的短时能量，保留落点和尾音的强弱变化。
    n = min(frame(30), len(y))
    e = np.cumsum(np.r_[0., y.astype(float)**2])
    return max(np.sqrt((e[n:] - e[:-n]).max() / n), np.max(abs(y)) / 9, 1e-7)


@lru_cache(maxsize=None)
def sample(key, start=0, end=None, speed=1., low=95, high=8800, fade=20):
    if key in ('deal', 'handling'):
        y = decode(key, '')
    else:
        pack, name = key.split('/')
        y = decode(pack, ('' if pack == 'rpg' else 'Audio/') + name + '.ogg')
    stop = frame(end) if end is not None else len(y)
    if not 0 <= frame(start) < stop <= len(y):
        raise ValueError((key, start, end, len(y) / RATE))
    y = y[frame(start):stop].astype(float)
    if speed != 1:
        y = signal.resample_poly(y, 100, round(100 * speed))
    y = signal.sosfilt(signal.butter(2, [low, high], 'bandpass', fs=RATE, output='sos'), y)
    return edge(y, .45 if not start else 3, fade)


def note(hz, ms, decay, bend=0):
    # 只用于短促的计数、调谐和系统提示。微弱泛音让小扬声器也能分辨音高。
    t = np.arange(frame(ms)) / RATE
    phase = 2 * np.pi * (hz * t + bend * .023 * (1 - np.exp(-t / .023)))
    return edge((np.sin(phase) + .14 * np.sin(2 * phase)) * np.exp(-t * 1000 / decay), 2, 10)


class Cue:
    def __init__(self):
        self.layers = []

    def add(self, at, db, y):
        self.layers.append((frame(at), y * 10**(db / 20) / strength(y)))

    def mix(self):
        y = np.zeros(max(i + len(layer) for i, layer in self.layers))
        for i, layer in self.layers:
            y[i:i+len(layer)] += layer
        return y


def counter(cue, name, rich):
    up = name == 'gainlp'
    if name == 'damage':
        cue.add(0, 0, sample('rpg/wood_03', speed=.87))
        cue.add(7, -2, sample('rpg/misc_02', 0, 300, low=55))
        if rich:
            cue.add(0, -5, sample('rpg/spell_fire_02', 0, 330, .89, high=4900, fade=100))
    elif up:
        cue.add(0, -6, sample('ui/confirmation_001', speed=1.16))
    else:
        cue.add(0, -5, sample('ui/drop_003'))
    # 滚动声共用同一个节拍。伤害有冲击，支付只保留轻按与计数。
    count = 9 if rich else 7
    for i in range(count):
        f = i / (count - 1)
        hz = (735 + 405*f) if up else (1120 - 395*f)
        cue.add(65 + f*280, -8 if name == 'damage' else -6, note(hz, 27, 13, 50))
    cue.add(390, -5, note(1318 if up else 587, 154, 48))
    cue.add(390, -10, sample('ui/click_001'))
    if rich:
        cue.add(410, -10, note(1760 if up else 392, 186, 51))


def summon(cue, name, rich):
    # 先交代卡片与召唤方式，再以统一落点表示登场。
    landing = {'summon': 55, 'specialsummon': 165, 'synchro': 415, 'xyz': 385,
               'fusion': 395, 'link': 318, 'ritual': 430, 'pendulum': 438}[name]
    cue.add(0, -7, sample('cards/card-slide-4', 20, 190, high=6500))
    if name == 'synchro':
        for i, hz in enumerate((587, 880, 1175, 1760)):
            cue.add(12 + 86*i, -8 + i, note(hz, 230, 78))
        cue.add(125, -7, sample('ui/maximize_001', speed=.88))
    elif name == 'xyz':
        for i in range(3):
            cue.add(i*105, -5+i, sample('rpg/lock_02', 28, 175, .64+.11*i, high=6100))
        cue.add(35, -6, sample('ui/minimize_006', speed=1.06))
    elif name == 'fusion':
        air = sample('rpg/spell_fire_05', 20, 540, high=5000, fade=130)
        cue.add(0, -4, edge(air[::-1], 80, 85))
        cue.add(82, -5, sample('rpg/spell_01', 30, 425, 1.18, fade=110))
    elif name == 'link':
        for i in range(3):
            cue.add(i*92, -6+i, sample('ui/toggle_002', speed=.72+.18*i))
            cue.add(i*92, -9, sample('rpg/lock_02', 35, 165, high=5700))
    elif name == 'ritual':
        cue.add(0, -7, sample('ui/confirmation_004', speed=.64))
        cue.add(55, -4, sample('rpg/spell_01', 0, 440, .85, high=3600, fade=110))
    elif name == 'pendulum':
        for i, hz in enumerate((880, 587, 1175)):
            cue.add(142*i, -5, note(hz, 260, 80))
            cue.add(142*i, -9, sample('ui/drop_002', speed=1.2 if i % 2 else .9))
    elif name == 'specialsummon':
        cue.add(0, -5, sample('ui/maximize_008'))
    normal = name == 'summon'
    cue.add(landing, -3, sample('rpg/wood_03', speed=1.18 if normal else .91))
    cue.add(landing, -3 if normal else 0, sample('rpg/misc_02', 0, 325, 1.22 if normal else .84, low=55))
    # 保留同一个落桌起音，各召唤方式的余韵沿用前半段的音色。
    tail, speed = {
        'summon': ('spell_fire_02', 1.07), 'specialsummon': ('spell_fire_01', 1.0),
        'synchro': ('spell_02', .78), 'xyz': ('spell_fire_07', .84),
        'fusion': ('spell_fire_05', 1.19), 'link': ('spell_02', 1.11),
        'pendulum': ('spell_fire_04', 1.28), 'ritual': ('spell_fire_06', .96),
    }[name]
    length = 530 if tail in ('spell_02', 'spell_fire_07') else (710 if rich else 550)
    cue.add(landing, -2, sample('rpg/'+tail, 0, length, speed, high=7500, fade=145))
    if rich:
        cue.add(landing+25, -4, sample('rpg/spell_01', speed=1.15 if normal else .88))
        if name in ('synchro', 'pendulum', 'ritual'):
            cue.add(landing+46, -6, sample('ui/confirmation_004', speed=speed))
        else:
            cue.add(landing+62, -7, sample('rpg/metal_03', 18, 365, .77, high=5300, fade=100))


def design(name, style):
    rich = style == 'C'
    cue = Cue()
    if name == 'shuffle':
        cue.add(0, 0, sample('deal', 5110, 5710, 1.16, high=5800, fade=70) if rich
                else sample('cards/card-fan-1', 120, 586, 1.12, low=285, high=5100, fade=55))
    elif name == 'draw':
        cue.add(0, 0, sample('deal', 15268, 15421, 1.18, high=7500) if rich
                else sample('deal', 16800, 16955, 1.3, high=6500))
    elif name == 'set':
        cue.add(0, 0, sample('deal', 25123, 25209, high=6300))
        cue.add(19, -9 if rich else -14, sample('ui/toggle_004'))
    elif name == 'flip':
        cue.add(0, 0, sample('deal', 23595, 23825, 1.42, high=6200) if rich
                else sample('deal', 19785, 19990, 1.28, high=6200))
        cue.add(108, -6, sample('ui/click_001'))
    elif name == 'activate':
        cue.add(0, -4, sample('rpg/lock_02', 30, 160, high=5200))
        cue.add(8, -2, sample('ui/maximize_001', speed=.73, fade=52))
        cue.add(78, 0, sample('rpg/spell_02', speed=.88 if rich else 1.12, high=7000))
        cue.add(145, -6, sample('ui/confirmation_004', speed=1.2))
        if rich:
            cue.add(210, -7, sample('rpg/spell_fire_05', 0, 655, 1.24, fade=155))
    elif name == 'question':
        cue.add(0, 0, sample('ui/question_002', speed=1.03 if rich else .93))
        cue.add(102, -5 if rich else -8, note(988 if rich else 880, 210, 65))
    elif name == 'chain':
        cue.add(0, -5, sample('rpg/chain_02', 0, 272, .58 if rich else .66, high=4700))
        cue.add(52, 0, sample('rpg/lock_02', 35, 172, .78))
        cue.add(71, -2, sample('ui/drop_003'))
        if rich:
            cue.add(69, -7, sample('rpg/metal_03', 35, 320, .85, high=5200))
    elif name == 'resolve':
        cue.add(0, -2, sample('rpg/chain_01', 80, 344, 1.18, high=5900))
        cue.add(28, 0, sample('ui/minimize_009', speed=.83 if rich else 1.18))
    elif name == 'negate':
        cue.add(0, -3, sample('ui/minimize_008', speed=.9))
        cue.add(30, 0, sample('ui/error_006', speed=1.12 if rich else 1.32))
        cue.add(85, -4, sample('rpg/spell_fire_07', 0, 530, .92, high=1750, fade=130))
        if rich:
            cue.add(112, -7, sample('rpg/lock_03', 0, 300, .65, high=2700))
    elif name in ('damage', 'pay', 'gainlp'):
        counter(cue, name, rich)
    elif name == 'nextturn':
        cue.add(0, -6, sample('ui/maximize_008'))
        for i, hz in enumerate((392, 587, 784) if rich else (392, 587)):
            cue.add(i*102, -2, note(hz, 360, 104))
            cue.add(i*102, -10, sample('ui/glass_002', speed=.64 + i*.12))
    elif name == 'phase':
        cue.add(0, 0, sample('ui/select_005' if rich else 'ui/select_004', 0, 202))
    elif name == 'attack':
        cue.add(0, 0, sample('rpg/spell_fire_07', 0, 552, 1.36 if rich else 1.6, fade=80))
        cue.add(45, -4, sample('rpg/spell_fire_02', 0, 427, 1.2, fade=125))
    else:
        summon(cue, name, rich)
    return cue.mix()
