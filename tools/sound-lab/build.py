"""生成本机离线试听页，经典版仅取自已启用的快照。"""

import base64
from io import BytesIO
import json
from pathlib import Path
import re

import numpy as np
from scipy import signal
from scipy.io import wavfile

from duel_cues import RATE, design

HERE = Path(__file__).resolve().parent
BUILD = HERE.parents[1] / 'build'
RESOURCES = BUILD / 'sideraygo-portable/resources'
OUTPUT = BUILD / 'sound-lab'

# 每个事件只存一次音频，片段可以按不同顺序重复引用。
EVENTS = [
    ('nextturn', '回合开始', -21), ('shuffle', '洗牌', -22), ('draw', '抽卡', -22),
    ('set', '盖卡', -23), ('flip', '翻卡', -22), ('summon', '通常召唤', -18),
    ('activate', '效果发动', -19), ('question', '发动询问', -22), ('chain', '连锁成立', -21),
    ('resolve', '连锁处理', -23), ('negate', '无效', -19),
    ('specialsummon', '特殊召唤', -18), ('ritual', '仪式召唤', -18), ('fusion', '融合召唤', -18),
    ('synchro', '同调召唤', -18), ('xyz', '超量召唤', -18), ('pendulum', '灵摆召唤', -18),
    ('link', '连接召唤', -18), ('phase', '阶段切换', -24), ('attack', '攻击', -20),
    ('damage', '受到伤害', -19), ('pay', '支付 LP', -22), ('gainlp', '恢复 LP', -21),
]
CARD_ACTIONS = {'shuffle', 'draw', 'set', 'flip'}
GENERIC = {'ritual', 'fusion', 'synchro', 'xyz', 'pendulum', 'link'}
# 原版没有独立的连锁处理提示。各类特殊召唤复用特召，支付与受伤共用扣血声。
ALIASES = {**{k: 'specialsummon' for k in GENERIC}, 'pay': 'damage'}
CHAIN = [
    ('activate', 0, 'C1 发动'), ('question', .84), ('activate', 1.48, 'C2 发动'),
    ('chain', 1.93, '接入 C2'), ('resolve', 2.59, '处理 C2'), ('negate', 3.03, 'C1 被无效'),
]
SCENES = {
    'duel': [
        ('nextturn', 0), ('shuffle', .75), ('draw', 1.46), ('set', 1.98), ('flip', 2.42),
        ('summon', 2.94), *((name, round(at+3.91, 3), *label) for name, at, *label in CHAIN),
        ('specialsummon', 7.86), ('synchro', 8.97), ('phase', 10.32), ('attack', 10.79),
        ('damage', 11.27), ('gainlp', 12.4),
    ],
    'chain': CHAIN,
    'summon': [(key, round(1.48*i, 3)) for i, key in enumerate(
        ('summon', 'specialsummon', 'ritual', 'fusion', 'synchro', 'xyz', 'pendulum', 'link'))],
    'lp': [('pay', 0), ('attack', 1.04), ('damage', 1.51), ('gainlp', 2.65)],
    'all': [(key, round(i * 1.48, 3)) for i, (key, _, _) in enumerate(EVENTS)],
}
LP_DELTA = {'damage': -2000, 'pay': -800, 'gainlp': 1000}


def without_cards(steps):
    # 关牌声后跳过相应时间段，回合提示与通常召唤之间不留数秒空档。
    result = []
    removed = 0
    for i, (name, at, *label) in enumerate(steps):
        if name in CARD_ACTIONS:
            removed += steps[i+1][1] - at
        else:
            result.append((name, round(at-removed, 3), *label))
    return result


TIMELINES = {key: dict(normal=steps, quiet=without_cards(steps)) for key, steps in SCENES.items()}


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
    mixes = {style: {} for style in 'BC'}
    for name, title, level in EVENTS:
        sources = {s: design(name, s) for s in 'BC'}
        if classic and name not in ALIASES and (classic / f'{name}.wav').is_file():
            sources['A'] = read_classic(classic / f'{name}.wav')
        clips = {}
        for style, raw in sources.items():
            y = balance(raw, level)
            clips[style] = encode(y)
            if style in mixes:
                mixes[style][name] = y * (.25 if name in CARD_ACTIONS else 1)
        rows.append(dict(name=name, title=title, card=name in CARD_ACTIONS, clips=clips,
                         alias=ALIASES.get(name), delta=LP_DELTA.get(name, 0)))
    for style, sounds in mixes.items():
        parts = [(round(start*RATE), sounds[key]) for key, start, *_ in SCENES['duel']]
        mix = np.zeros(max(offset + len(y) for offset, y in parts))
        for offset, y in parts:
            mix[offset:offset+len(y)] += y
        assert abs(mix).max() < 1
        wavfile.write(output / f'{style}.wav', RATE, pcm(mix))
    template = (HERE / 'template.html').read_text(encoding='utf-8')
    page = template.replace('/* CLIPS */ []', json.dumps(rows, ensure_ascii=False))
    page = page.replace('/* SCENES */ {}', json.dumps(TIMELINES, ensure_ascii=False))
    (output / 'index.html').write_text(page, encoding='utf-8')
    print(f"第 3 版 · 决斗盘和星海各 {len(rows)} 段 · {len(SCENES)} 种播放顺序")
    print(output / 'index.html')


if __name__ == '__main__':
    build(OUTPUT, classic_dir())
