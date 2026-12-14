"""从最终试听页解码验证音源、两种增益和全部混搭。"""

import base64
from io import BytesIO
from itertools import product
import json

import numpy as np
from scipy.io import wavfile

from build import HERE, RATE, classic_dir, read_classic
from round4 import CUES, DEST, RAW_DB, loudness, source, stereo


def check():
    page = (DEST / 'index.html').read_text(encoding='utf-8')
    rows, _ = json.JSONDecoder().raw_decode(page.split('const rows = ', 1)[1])
    manifest = json.loads((HERE / 'round4.json').read_text(encoding='utf-8'))
    assert [row['name'] for row in rows] == list(CUES)
    seen = set()
    sounds = []
    for row in rows:
        name = row['name']
        title, at, target = CUES[name]
        assert (title, at) == (row['title'], row['at'])
        assert len(row['clips']) == len(manifest[name]) + 1 == 6
        assert len({item['author'] for item in manifest[name]}) == 5
        group = []
        for i, clip in enumerate(row['clips']):
            if i:
                item = manifest[name][i-1]
                assert item['sha256'] not in seen and clip['page'] == item['page']
                seen.add(item['sha256'])
                original = source(item, False)
            else:
                original = read_classic(classic_dir() / f'{name}.wav')
            rate, data = wavfile.read(BytesIO(base64.b64decode(clip['wav'], validate=True)))
            assert rate == RATE and data.dtype == np.int16
            assert round(len(data)*1000/RATE) == clip['ms']
            y = stereo(data.astype(float) / 32767)
            assert 0 < abs(y).max() < 1
            raw = y * clip['raw']
            assert np.allclose(raw, stereo(original) * 10**(RAW_DB / 20), atol=1e-5)
            matched = y * clip['matched']
            assert abs(loudness(matched) - target) <= .2, (name, i, loudness(matched))
            group.append(dict(raw=raw, matched=matched))
        sounds.append(group)

    for mode in ('raw', 'matched'):
        starts = [round(row['at'] * RATE) for row in rows]
        length = max(at + len(clip[mode]) for at, group in zip(starts, sounds) for clip in group)
        mix = np.zeros((length, 2))
        peak = 0
        for combination in product(*sounds):
            mix.fill(0)
            for at, clip in zip(starts, combination):
                y = clip[mode]
                mix[at:at+len(y)] += y
                peak = max(peak, abs(y).max())
            peak = max(peak, abs(mix).max())
        assert peak < 1
        print(f'{mode} · 18 段单听和 216 种连段，最高采样峰值 {20*np.log10(peak):.2f} dBFS')


if __name__ == '__main__':
    check()
