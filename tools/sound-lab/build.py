"""生成本机离线试听页，经典版仅取自已启用的快照。"""

import base64
from io import BytesIO
import json
from pathlib import Path
import re

import numpy as np
from scipy import signal
from scipy.io import wavfile

from samples import CUTS, RATE, clip

HERE = Path(__file__).resolve().parent
BUILD = HERE.parents[1] / 'build'
RESOURCES = BUILD / 'sideraygo-portable/resources'
OUTPUT = BUILD / 'sound-lab'

# 事件、显示名、时间点、单项试听目标电平（dB）。
EVENTS = [
    ('shuffle', '洗牌', 0, -20),
    ('draw', '抽卡', .84, -21),
    ('set', '盖卡', 1.41, -22),
    ('flip', '翻卡', 1.96, -21),
    ('summon', '通常召唤', 2.66, -18),
    ('activate', '效果发动', 3.39, -19),
    ('question', '发动询问', 4.02, -22),
    ('negate', '无效', 4.84, -19),
    ('specialsummon', '特殊召唤', 5.55, -18),
]
CARD_ACTIONS = {'shuffle', 'draw', 'set', 'flip'}


def classic_dir():
    active = RESOURCES / 'active.json'
    if active.exists():
        key = json.loads(active.read_text(encoding='utf-8-sig')).get('snapshot')
        if isinstance(key, str) and re.fullmatch('[0-9a-fA-F]{64}', key):
            return RESOURCES / 'versions' / key / 'sound'
    return None


def read_classic(path):
    rate, raw = wavfile.read(path)
    if raw.dtype != np.int16:
        raise ValueError(f'{path.name} 需要 16 位 PCM')
    return signal.resample_poly(raw.astype(float) / 32768, RATE, rate)


def balance(y, level):
    # 粗略对齐最响的 60ms，避免长尾、头部静音和低频主导比较。
    filtered = signal.sosfilt(signal.butter(2, 110, 'high', fs=RATE, output='sos'), y, axis=0)
    weighted = signal.lfilter([1.45, -.45], [1], filtered, axis=0)
    power = np.mean(weighted.reshape(len(y), -1)**2, axis=1)
    window = min(len(y), round(.06 * RATE))
    energy = np.cumsum(np.r_[0., power])
    rms = np.sqrt(np.max(energy[window:] - energy[:-window]) / window)
    gain = min(10**(level / 20) / max(rms, 1e-8), .74 / max(abs(y).max(), 1e-8))
    return y * gain


def pcm(y):
    return np.round(y * 32767).astype('<i2')


def encode(y):
    stream = BytesIO()
    wavfile.write(stream, RATE, pcm(y))
    peaks = [round(float(abs(block).max()), 3) for block in np.array_split(y, 96)]
    return dict(wav=base64.b64encode(stream.getvalue()).decode('ascii'),
                peaks=peaks, ms=round(len(y) * 1000 / RATE))


def build(output, classic):
    output.mkdir(parents=True, exist_ok=True)
    rows = []
    mixes = {style: [] for style in 'BC'}
    for name, title, start, level in EVENTS:
        sources = {s: clip(*cut) for s, cut in zip('BC', CUTS[name], strict=True)}
        if classic and (classic / f'{name}.wav').is_file():
            sources['A'] = read_classic(classic / f'{name}.wav')
        clips = {}
        for style, raw in sources.items():
            y = balance(raw, level)
            clips[style] = encode(y)
            if style in mixes:
                mixes[style].append((round(RATE * start), y * (.25 if name in CARD_ACTIONS else 1)))
        rows.append(dict(name=name, title=title, start=start, card=name in CARD_ACTIONS, clips=clips))
    for style, parts in mixes.items():
        mix = np.zeros(max(offset + len(y) for offset, y in parts))
        for offset, y in parts:
            mix[offset:offset+len(y)] += y
        assert abs(mix).max() < 1
        wavfile.write(output / f'{style}.wav', RATE, pcm(mix))
    template = (HERE / 'template.html').read_text(encoding='utf-8')
    page = template.replace('/* CLIPS */ []', json.dumps(rows, ensure_ascii=False))
    (output / 'index.html').write_text(page, encoding='utf-8')
    print(f"经典 {sum('A' in row['clips'] for row in rows)}/{len(rows)} · 轻触与对局各 {len(rows)}")
    print(output / 'index.html')


if __name__ == '__main__':
    build(OUTPUT, classic_dir())
