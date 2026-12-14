"""第二轮试听的 CC0 音源和剪辑点。来源及制作方式见 sources.md。"""

from functools import lru_cache
import hashlib
from pathlib import Path
import subprocess
from urllib.request import urlopen
from zipfile import ZipFile

import numpy as np
from scipy import signal

RATE = 48000
CACHE = Path(__file__).resolve().parents[2] / 'build/sound-lab/sources'
OGA = 'https://opengameart.org/sites/default/files/'
FS = 'https://cdn.freesound.org/previews/'
PACKS = {
    'deal': (FS + '734/734631_13973196-hq.mp3',
             'f11508df6794a01b716501e02f88fa0a4ba494b61f057e09b2e95e890407c234'),
    'handling': (FS + '767/767311_15758192-hq.mp3',
                 '30a8dd091adc8651acfc846133d2847264ee2b427cd13aceed9462b34ce4c492'),
    'cards': (OGA + 'kenney_casino-audio.zip',
              'f36250766ac5bc378c13708ddf12a23a8e54a3251f8d482c7536e51b5dbafa18'),
    'ui': (OGA + 'kenney_interfaceSounds.zip',
           'f2193d072726d6758a5f7871b2dcc54dcce0d5c35c6f0a62f92549b327c81232'),
    'rpg': (OGA + '80-CC0-RPG-SFX_0.zip',
            '1c2f06ff4e8563b5b8b745b23cf213c1474142a69bb82bd8f5e10d9b3f7a7bbd'),
}

# 每个事件只剪一条素材，起止位置以毫秒计。前四行另有整段试听的牌声开关。
CUTS = {
    'shuffle': (('deal', '', 5080, 5820), ('cards', 'Audio/card-fan-1.ogg', 20, 695)),
    'draw': (('deal', '', 16775, 17020), ('cards', 'Audio/card-slide-4.ogg', 0, 285)),
    'set': (('deal', '', 26495, 26780), ('cards', 'Audio/card-place-1.ogg', 85, 320)),
    'flip': (('deal', '', 22735, 23065), ('cards', 'Audio/card-slide-6.ogg', 35, 375)),
    'summon': (('handling', '', 7880, 8180), ('cards', 'Audio/card-place-3.ogg', 250, 655)),
    'activate': (('ui', 'Audio/glass_001.ogg'), ('rpg', 'spell_01.ogg')),
    'question': (('ui', 'Audio/question_004.ogg'), ('ui', 'Audio/question_001.ogg')),
    'negate': (('ui', 'Audio/error_007.ogg'), ('ui', 'Audio/error_003.ogg')),
    'specialsummon': (('rpg', 'spell_fire_07.ogg'), ('rpg', 'spell_fire_05.ogg')),
}


def digest(data):
    return hashlib.sha256(data).hexdigest()


@lru_cache(maxsize=None)
def source(pack):
    url, expected = PACKS[pack]
    path = CACHE / url.split('/')[-1]
    if not path.exists():
        raise FileNotFoundError(f'缺少 {path.name}，请先运行 python -B tools/sound-lab/samples.py')
    if digest(path.read_bytes()) != expected:
        raise ValueError(f'{path.name} 校验不符，请核对作者发布页和版本')
    return path


@lru_cache(maxsize=None)
def decode(pack, member):
    path = source(pack)
    if member:
        with ZipFile(path) as archive:
            data = archive.read(member)
    else:
        data = path.read_bytes()
    # 使用浮点解码，避免压缩音源在音量校准之前削波。
    audio = subprocess.run(
        ['ffmpeg', '-v', 'error', '-i', 'pipe:0', '-ac', '1', '-ar', str(RATE), '-f', 'f32le', '-'],
        input=data, stdout=subprocess.PIPE, check=True)
    return np.frombuffer(audio.stdout, dtype='<f4')


def clip(pack, member, start=0, end=None):
    y = decode(pack, member)
    begin = round(start * RATE / 1000)
    stop = len(y) if end is None else round(end * RATE / 1000)
    if not 0 <= begin < stop <= len(y):
        raise ValueError(f'{pack}/{member} 剪辑点超出音频范围')
    y = y[begin:stop].astype(float)
    if pack in ('deal', 'handling', 'cards'):
        # 减少近距离录音的桌面低频和高频摩擦声，保留原始速度、音高与动态。
        y = signal.sosfilt(signal.butter(2, [95, 7200], 'bandpass', fs=RATE, output='sos'), y)
    attack = 192 if start else 24
    y[:attack] *= np.linspace(0, 1, attack)
    y[-960:] *= np.linspace(1, 0, 960)
    return y


if __name__ == '__main__':
    CACHE.mkdir(parents=True, exist_ok=True)
    for pack, (url, expected) in PACKS.items():
        dest = CACHE / url.split('/')[-1]
        if not dest.exists():
            with urlopen(url, timeout=45) as response:
                data = response.read(5_000_000)
            if digest(data) != expected:
                raise ValueError(f'{dest.name} 下载校验失败')
            dest.write_bytes(data)
        print(source(pack).name, 'OK')
