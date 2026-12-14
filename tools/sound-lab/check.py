"""检查生成页里的实际样音和两档播放间隔下的混音峰值。"""

import base64
from io import BytesIO
import json

import numpy as np
from scipy.io import wavfile

from build import CARD_ACTIONS, EVENTS, OUTPUT, RATE, TIMELINES


def check(output=OUTPUT):
    page = (output / 'index.html').read_text(encoding='utf-8')
    rows, _ = json.JSONDecoder().raw_decode(page.split('const rows = ', 1)[1])
    assert [row['name'] for row in rows] == [event[0] for event in EVENTS]
    assert {row['name'] for row in rows if row['card']} == CARD_ACTIONS
    originals = {s: [] for s in 'BC'}
    scenes, _ = json.JSONDecoder().raw_decode(page.split('const scenes = ', 1)[1])
    assert scenes == json.loads(json.dumps(TIMELINES))
    assert [e[0] for e in scenes['all']['normal']] == [row['name'] for row in rows]
    samples = {}
    for row in rows:
        clips = {}
        for style, clip in row['clips'].items():
            rate, data = wavfile.read(BytesIO(base64.b64decode(clip['wav'], validate=True)))
            assert rate == RATE and data.dtype == np.int16
            assert round(len(data) * 1000 / RATE) == clip['ms']
            assert 0 < np.abs(data.astype(float)).max() < 32767
            clips[style] = data.reshape(len(data), -1)
        assert not np.array_equal(clips['B'], clips['C'])
        samples[row['name']] = clips
    for row in rows:
        if row['alias'] and 'A' in samples[row['alias']]:
            samples[row['name']]['A'] = samples[row['alias']]['A']
    for name, start, *_ in scenes['duel']['normal']:
        for style in originals:
            data = samples[name][style][:, 0].astype(float)
            originals[style].append((round(start*RATE), data * (.25 if name in CARD_ACTIONS else 1)))
    for scene, variants in scenes.items():
        assert [e[0] for e in variants['quiet']] == [e[0] for e in variants['normal'] if e[0] not in CARD_ACTIONS]
        for variant, steps in variants.items():
            if variant == 'quiet' and steps == variants['normal']:
                continue
            assert all(a[1] < b[1] for a, b in zip(steps, steps[1:]))
            for speed in (1, 2):
                tracks = [(round(start*RATE/speed), samples[name]) for name, start, *_ in steps]
                check_peaks(scene+' '+variant, speed, tracks)
    for style in 'BC':
        rate, mix = wavfile.read(output / f'{style}.wav')
        parts = originals[style]
        assert rate == RATE and len(mix) == max(at + len(y) for at, y in parts)
        expected = np.zeros(len(mix))
        for at, data in parts:
            expected[at:at+len(data)] += data
        assert abs(mix - expected).max() <= 1
        assert np.abs(mix.astype(float)).max() < 32767


def check_peaks(scene, speed, tracks):
    length = max(at + len(y) for at, clips in tracks for y in clips.values())
    low = np.zeros((length, 2))
    high = np.zeros_like(low)
    # 每个采样点分别取该行动作可选的最小值和最大值，覆盖任意逐项组合。
    for at, clips in tracks:
        n = max(map(len, clips.values()))
        # 同时覆盖静音牌声的情形，轻声档处于两端之间。
        options = np.zeros((len(clips) + 1, n, 2))
        for i, data in enumerate(clips.values()):
            options[i, :len(data)] = data
        low[at:at+n] += options.min(axis=0)
        high[at:at+n] += options.max(axis=0)
    peak = max(high.max(), -low.min()) / 32767
    print(f'{scene} {speed}x peak {peak:.3f}')
    assert peak < 1


if __name__ == '__main__':
    check()
