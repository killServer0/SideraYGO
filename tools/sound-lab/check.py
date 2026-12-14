"""检查生成页里的实际样音和两档播放间隔下的混音峰值。"""

import base64
from io import BytesIO
import json

import numpy as np
from scipy.io import wavfile

from build import CARD_ACTIONS, EVENTS, OUTPUT, RATE


def check(output=OUTPUT):
    page = (output / 'index.html').read_text(encoding='utf-8')
    rows, _ = json.JSONDecoder().raw_decode(page.split('const rows = ', 1)[1])
    assert [row['name'] for row in rows] == [event[0] for event in EVENTS]
    assert {row['name'] for row in rows if row['card']} == CARD_ACTIONS
    originals = {s: [] for s in 'BC'}
    for speed in (1, 2):
        tracks = []
        for row in rows:
            start = round(row['start'] * RATE / speed)
            clips = {}
            for style, clip in row['clips'].items():
                rate, data = wavfile.read(BytesIO(base64.b64decode(clip['wav'], validate=True)))
                assert rate == RATE and data.dtype == np.int16
                assert round(len(data) * 1000 / RATE) == clip['ms']
                assert 0 < np.abs(data.astype(float)).max() < 32767
                clips[style] = data.reshape(len(data), -1)
                if speed == 1 and style in originals:
                    originals[style].append((start, data.astype(float) * (.25 if row['card'] else 1)))
            assert not np.array_equal(clips['B'], clips['C'])
            tracks.append((start, clips))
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
        print(f'{speed}x peak {peak:.3f}')
        assert peak < 1
    for style in 'BC':
        rate, mix = wavfile.read(output / f'{style}.wav')
        parts = originals[style]
        assert rate == RATE and len(mix) == max(at + len(y) for at, y in parts)
        expected = np.zeros(len(mix))
        for at, data in parts:
            expected[at:at+len(data)] += data
        assert abs(mix - expected).max() <= 1
        assert np.abs(mix.astype(float)).max() < 32767


if __name__ == '__main__':
    check()
