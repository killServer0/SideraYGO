"""把录音台的已选 ZIP 制作成本地配音包，不改动源文件和游戏快照。"""

import argparse
from io import BytesIO
from pathlib import Path
from zipfile import ZipFile

import numpy as np
from scipy import signal
from scipy.io import wavfile

from build import pcm, RATE
from round4 import loudness
from round5 import CUES, archive, design, ms
from studio import SCRIPT

EXTRA = set(line.split()[0] for line in SCRIPT.split('扩展配音\n')[1].splitlines())
NAMES = [line.split()[0] for line in SCRIPT.splitlines() if ' ' in line]
LIGHT = set('cardpick carddrop button menu info question phase chatmessage shuffle addcounter removecounter resolve'.split())
FEATURED = set('summon activate specialsummon ritual fusion synchro xyz pendulum link nextturn attack directattack'.split())


def master(y, level):
    # 不改变语速或音高，同时限制采样和重建峰值。轻声拟音不做强压缩。
    peak = abs(signal.resample_poly(y, 4, 1, axis=0)).max()
    if peak < 1e-5 or not np.isfinite(peak):
        raise ValueError('空白或无效录音')
    return y * min(.76 / peak, 10**((level-loudness(y))/20))


def clean(raw, name):
    y = raw.astype(float) / 32768
    y = signal.sosfilt(signal.butter(2, 65, 'highpass', fs=RATE, output='sos'), y)
    # 以 5 ms 为单位找首尾，保留吸气、齿音和尾韵，避开中间的语气停顿。
    energy = np.add.reduceat(y*y, np.arange(0, len(y), ms(5)))
    active = np.flatnonzero(energy > energy.max() * .00016)
    if not len(active):
        raise ValueError(f'{name} 录音为空')
    begin = max(0, active[0]*ms(5)-ms(25))
    end = (active[-1]+1)*ms(5)+ms(70)
    y = y[begin:end]
    y[:ms(3)] *= np.linspace(0, 1, ms(3))
    y[-ms(12):] *= np.linspace(1, 0, ms(12))
    level = -25 if name in LIGHT else -19 if name in FEATURED else -21
    return master(y, level)


def star(voice, fx, lead):
    # 在句尾前进入，左右声道共用居中人声。
    at = max(0, len(voice)-ms(lead))
    output = np.zeros((max(len(voice), at+len(fx)), 2))
    output[:len(voice)] += voice[:, None]
    output[at:at+len(fx)] += master(fx, -28)
    return master(output, -20)


def build(source, output, fetch=False):
    if output.exists():
        raise FileExistsError(f'请使用新的输出目录 {output}')
    with archive('B', fetch) as pack:
        effects = dict(zip(CUES, design('B', pack), strict=True))
    files = {}
    with ZipFile(source) as z:
        for name in NAMES:
            member = ('extra/' if name in EXTRA else 'sound/') + name + '.wav'
            if member not in z.namelist():
                continue
            if z.namelist().count(member)!=1 or z.getinfo(member).file_size > 3_000_000:
                raise ValueError(f'{member} 重复或过长')
            rate, raw = wavfile.read(BytesIO(z.read(member)))
            if rate != RATE or raw.ndim != 1 or raw.dtype != np.int16 or len(raw) < ms(50):
                raise ValueError(f'{member} 不是录音台导出的 48 kHz 单声道 PCM16')
            voice = clean(raw, name)
            files[f'voice/{name}.wav'] = voice
            if name in effects:
                lead = {'summon': 370, 'activate': 130, 'negate': 110}[name]
                files[f'star/{name}.wav'] = star(voice, effects[name], lead)
    if not files:
        raise ValueError('未找到录音台导出的选用录音')
    output.mkdir(parents=True)
    for path, data in files.items():
        target = output / path
        target.parent.mkdir(exist_ok=True)
        wavfile.write(target, RATE, pcm(data))
    print(f'已生成 {sum(p.startswith("voice/") for p in files)} 条个人配音，'
          f'{sum(p.startswith("star/") for p in files)} 条星海混音')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--fetch', action='store_true', help='下载缺少的星海底音素材')
    args = parser.parse_args()
    build(args.source, args.output, args.fetch)
