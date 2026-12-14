"""核对录音清单、原版对照、双响间隔和整套试听的峰值。"""

import base64
from io import BytesIO
import json

import numpy as np
from scipy.io import wavfile

from round4 import loudness, stereo
from round5 import CUES, DEST, RATE, classic_dir, ms, read_classic


def decode(clip):
    rate, pcm = wavfile.read(BytesIO(base64.b64decode(clip['wav'], validate=True)))
    assert rate == RATE and pcm.dtype == np.int16
    y = stereo(pcm.astype(float) / 32767) * clip['matched']
    assert 0 < abs(y).max() < .9
    return y


def check():
    page = (DEST / 'index.html').read_text(encoding='utf-8')
    assert '/* STUDIO */' not in page and 'getUserMedia' in page

    def parse(key):
        return json.JSONDecoder().raw_decode(page.split(f'const {key} = ', 1)[1])[0]

    rows = parse('rows')
    items = parse('items')
    directory = classic_dir()
    assert len({i['name'] for i in items}) == len(items) == 41
    assert [i['name'] for i in items[:3]] == list(CUES)
    originals = {p.stem for p in directory.glob('*.wav')}
    assert {i['name'] for i in items if not i['extra']} == originals
    assert len(originals) == 33
    for i, item in enumerate(items):
        assert item['line'] and item['sound']
        if item['extra']:
            assert 'reference' not in item
            continue
        ref = rows[0]['clips'][i] if i < 3 else item['reference']
        y = decode(ref)
        classic = stereo(read_classic(directory / (item['name'] + '.wav')))
        assert np.allclose(y / abs(y).max(), classic / abs(classic).max(), atol=5e-5)

    assert [r['key'] for r in rows] == list('ABCD')
    assert len({r['url'] for r in rows[1:]}) == 3
    for row in rows:
        mix = np.zeros((ms(5000), 2))
        for clip, (label, at, target) in zip(row['clips'], CUES.values(), strict=True):
            assert (clip['label'], clip['at']) == (label, at)
            y = decode(clip)
            assert abs(loudness(y)-target) <= .2
            start = ms(at * 1000)
            mix[start:start+len(y)] += y
            if row['key'] != 'A' and label == '效果发动':
                # 两个敲击都要有可辨识的能量，不能由一次敲击的尾音代替第二声。
                energy = np.add.reduceat((y*y).mean(axis=1), np.arange(0, len(y), ms(10)))
                a = energy[:21].argmax()
                b = 22 + energy[22:].argmax()
                assert b-a >= 10 and energy[a:b].min() < min(energy[a], energy[b]) * .45
        assert abs(mix).max() < .95
        assert abs(mix).max() * .46 + .53 < 1
        print(row['title'], '整套峰值', round(20*np.log10(abs(mix).max()), 2), 'dBFS')
    print('33 项原版参考，8 项扩展，4 套连段')


if __name__ == '__main__':
    check()
