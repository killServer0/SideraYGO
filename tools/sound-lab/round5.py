"""第五版。每套只用一个音效包，以同一对提示音贯穿三个动作。"""

import argparse
from fractions import Fraction
from hashlib import sha256
import json
import subprocess
from urllib.request import urlopen
from zipfile import ZipFile

import numpy as np
from scipy import signal

from build import HERE, OUTPUT, RATE, classic_dir, read_classic
from round4 import CUES, clip
from studio import catalog

DEST = OUTPUT / 'round5'
CACHE = OUTPUT / 'review5'
ROOT = 'https://opengameart.org/'
PACKS = {
    'B': ('星海', 'rubberduck', '60-cc0-sci-fi-sfx', '60-sci-fi-sfx_0.zip',
          '11ebf7d8c4ece445128eeb95c969e0ed36ff34fc2c8ef0e04a154d62e2f938f8'),
    'C': ('决斗盘', 'rubberduck', '50-cc0-sci-fi-sfx', 'sci-fi-sfx.zip',
          '7824c08e54b5b68d6c70ced9d8fe9e47f86ce19c1d8d47d093e1dc1b579f78ec'),
    'D': ('星轨', 'Kenney', 'sci-fi-sounds', 'sci-fi_sounds.zip',
          '119340f351a5098ad814f78719438c0da355a9ce8a4c8a3af6a8d48aa3d49e04'),
}


def archive(key, fetch):
    _, _, slug, filename, expected = PACKS[key]
    path = CACHE / (slug + '.zip')
    if path.exists():
        data = path.read_bytes()
    elif fetch:
        with urlopen(ROOT + 'sites/default/files/' + filename, timeout=90) as response:
            data = response.read()
    else:
        raise FileNotFoundError(f'缺少 {path.name}，请先运行 round5.py --fetch')
    if sha256(data).hexdigest() != expected:
        raise ValueError(f'{path.name} 校验失败')
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    return ZipFile(path)


def ms(value):
    return round(value * RATE / 1000)


def shape(y, *points):
    times, values = zip(*points)
    return y * np.interp(np.arange(len(y)), [ms(t) for t in times], values)


def band(y, low, high):
    filt = signal.butter(2, (low, high), btype='bandpass', fs=RATE, output='sos')
    return signal.sosfilt(filt, y)


def speed(y, factor):
    ratio = Fraction(1 / factor).limit_denominator(300)
    return signal.resample_poly(y, ratio.numerator, ratio.denominator)


def sample(pack, name, factor=1, start=0, end=None):
    data = pack.read(name + '.ogg')
    audio = subprocess.check_output([
        'ffmpeg', '-v', 'error', '-i', 'pipe:0', '-ac', '1', '-ar', str(RATE), '-f', 'f32le', '-'],
        input=data)
    y = np.frombuffer(audio, '<f4').astype(float)[ms(start):None if end is None else ms(end)]
    y[:ms(2)] *= np.linspace(0, 1, ms(2))
    y[-ms(12):] *= np.linspace(1, 0, ms(12))
    return speed(y, factor)


def mix(*parts):
    # 相对各段最响的 40 ms 调节，不压平段内的起伏。
    out = np.zeros(max(ms(t) + len(y) for t, _, y in parts))
    for t, db, y in parts:
        window = ms(40)
        energy = np.cumsum(np.r_[0., y*y])
        rms = np.sqrt((energy[window:] - energy[:-window]).max() / window)
        out[ms(t):ms(t)+len(y)] += y * (10**(db/20) / rms)
    return out


def space(y, key):
    # 同套共用一个立体声房间的脉冲响应，近处保留直达声。固定种子便于复现。
    decay, amount, high = {'B': (610, .36, 8400), 'C': (260, .20, 7300),
                           'D': (400, .28, 6800)}[key]
    dry = band(y, 85, high)
    rng = np.random.default_rng(ord(key))
    channels = []
    for _ in range(2):
        impulse = band(rng.standard_normal(ms(decay)), 240, high * .78)
        impulse *= np.exp(-6 * np.arange(len(impulse)) / len(impulse))
        impulse[:ms(16)] = 0
        impulse *= amount / np.linalg.norm(impulse)
        impulse[0] = 1
        channels.append(signal.fftconvolve(dry, impulse))
    stereo = np.column_stack(channels)
    # 只缩短渲染末端的静默，保留低至峰值 −60 dB 的尾音和最后的淡出。
    audible = np.flatnonzero(abs(stereo).max(axis=1) > abs(stereo).max() * .001)
    out = stereo[:audible[-1]+ms(35)]
    out[-ms(20):] *= np.linspace(1, 0, ms(20))[:, None]
    return out


def interrupt(y, beats):
    # 在两次放电中各保留细碎、不等长的断续，尾部迅速闭合。
    t = np.arange(len(y)) / RATE
    ripple = .72 + .28 * np.cos(2*np.pi*(64*t + 39*t*t))
    return shape(y * ripple, *beats)


def ring(note, frequency, decay):
    # 用样音本身激励窄带共鸣，保留敲击起音，第二声可以多响一会儿。
    radius = np.exp(-1 / ms(decay))
    poles = [1, -2 * radius * np.cos(2*np.pi*frequency / RATE), radius**2]
    tail = signal.lfilter([1, 0, -1], poles, np.pad(note, (0, ms(5*decay))))
    return mix((0, 0, note), (0, -4, tail))


def design(key, pack):
    if key == 'B':
        # 星海。高处的风声由远及近，双响升五度，失效时留下细碎的高频。
        first = sample(pack, 'sfx_02a', .80)
        second = sample(pack, 'sfx_02b', 1.20)
        wind = sample(pack, 'sfx_04b', .60)
        body = sample(pack, 'sfx_08a', .89)
        rush = mix((0, 0, wind), (0, -6, body))
        arc = mix((0, 0, sample(pack, 'sfx_14c', .72)), (178, -2, sample(pack, 'sfx_13a', .65)))
        gap, crest = 214, 508
    elif key == 'C':
        # 决斗盘。收紧风声和双响间距，保留蜂鸣声的高次谐波。
        first = sample(pack, 'beep_01', .66, 30, 190)
        second = speed(first, 4/3)
        body = shape(sample(pack, 'misc_12', 1.12), (0, 0), (205, .32), (430, 1), (710, 0))
        rush = mix((0, -3, body), (237, 0, sample(pack, 'misc_11', .95)))
        arc = mix((0, 0, sample(pack, 'misc_09', .70, 0, 530)),
                  (0, -2, sample(pack, 'misc_04', .91)))
        gap, crest = 168, 414
    else:
        # 星轨。从同一个计算机提示音中取两段稳定音高，叠一层轻微金属共鸣。
        note = sample(pack, 'Audio/computerNoise_000', 1, 359, 488)
        metal = band(sample(pack, 'Audio/impactMetal_003', 1.65), 870, 5000)
        first = mix((0, 0, note), (0, -11, metal))
        second = speed(first, 1.5)
        sweep = sample(pack, 'Audio/doorClose_002', .88)
        sweep = shape(sweep, (0, 0), (248, .33), (530, 1), (610, 0))
        rush = mix((0, 0, sweep), (425, -6, sample(pack, 'Audio/doorOpen_001', .77)),
                   (398, -8, sample(pack, 'Audio/forceField_002', 1.08)))
        buzz = sample(pack, 'Audio/forceField_002', .94)
        sparks = sample(pack, 'Audio/doorOpen_002', .63)
        arc = mix((0, -2, np.tanh(4 * buzz / abs(buzz).max())), (0, 0, sparks))
        gap, crest = 192, 480

    # 三个动作共用这套的双响音色。登场只露出反向的泛音，发动完整敲出两声，
    # 无效时将第二声向下拉并切断，电流沿用同一双响间隔。
    glint = shape(first[::-1], (0, 0), (len(first)*1000/RATE, 1))
    summon = mix((0, 0, rush), (crest - len(glint)*1000/RATE, -13, glint))
    f1, f2, decay = {'B': (1182, 1781, 165), 'C': (1339, 1787, 90),
                     'D': (1034, 1552, 125)}[key]
    activate = mix((56, -1, ring(first, f1, 62)), (56+gap, 0, ring(second, f2, decay)))
    broken = shape(speed(second, .51), (0, 0), (12, 1), (84, .25), (120, 0))
    arc = interrupt(arc, [(0, .1), (16, 1), (gap*.56, .76), (gap*.69, .04), (gap*.9, .04),
                          (gap, 1), (gap+93, .69), (gap+255, 0)])
    negate = mix((0, 0, arc), (1, -9, broken), (gap, -12, speed(broken, .82)))
    return [space(y, key) for y in (summon, activate, negate)]


def build(fetch):
    directory = classic_dir()
    if directory is None:
        raise FileNotFoundError('需要活动资源快照作为原版对照')
    rows = []
    for key in 'ABCD':
        if key == 'A':
            audio = [read_classic(directory / f'{name}.wav') for name in CUES]
            row = dict(key=key, title='原版')
        else:
            title, author, slug, *_ = PACKS[key]
            with archive(key, fetch) as pack:
                audio = design(key, pack)
            row = dict(key=key, title=title, author=author, url=ROOT+'content/'+slug)
        row['clips'] = []
        for y, (label, at, target) in zip(audio, CUES.values(), strict=True):
            item = clip(y, target, label, at=at)
            # 各套设计在混音阶段的电平任意，页面统一按各动作对齐后播放。
            del item['raw']
            row['clips'].append(item)
        rows.append(row)
    template = (HERE / 'round5.html').read_text(encoding='utf-8')
    template = template.replace('/* STUDIO */', (HERE / 'studio.js').read_text(encoding='utf-8'))
    data = json.dumps(rows, ensure_ascii=False, separators=(',', ':'))
    items = json.dumps(catalog(directory), ensure_ascii=False, separators=(',', ':'))
    template = template.replace('/* SCRIPT */ []', items)
    DEST.mkdir(parents=True, exist_ok=True)
    (DEST / 'index.html').write_text(template.replace('/* CLIPS */ []', data), encoding='utf-8')
    print(DEST / 'index.html')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--fetch', action='store_true', help='下载并校验缺少的 CC0 音效包')
    build(parser.parse_args().fetch)
