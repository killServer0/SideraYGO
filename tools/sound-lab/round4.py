"""第四轮单素材对照。只读取活动快照和校验过的 Freesound HQ 预览。"""

import argparse
import hashlib
import json
import re
import subprocess
from urllib.request import urlopen

import numpy as np

from build import HERE, OUTPUT, RATE, classic_dir, encode, pcm, read_classic

DEST = OUTPUT / 'round4'
CACHE = OUTPUT / 'review4'
# 连段的起点（秒）和各组对齐的 LUFS。给无效的强低频瞬态多留一点峰值余量。
CUES = {'summon': ('通常召唤', 0, -20), 'activate': ('效果发动', 1.05, -20),
        'negate': ('无效', 2.2, -22)}
RAW_DB = -12


def source(item, fetch):
    path = CACHE / (item['id'] + '.mp3')
    if path.exists():
        data = path.read_bytes()
    elif fetch:
        with urlopen(item['url'], timeout=30) as response:
            data = response.read()
    else:
        raise FileNotFoundError(f'缺少 {path}，请先执行 round4.py --fetch')
    if hashlib.sha256(data).hexdigest() != item['sha256']:
        raise ValueError(f'{path} 摘要不匹配')
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    channels = int(subprocess.check_output([
        'ffprobe', '-v', 'error', '-select_streams', 'a:0', '-show_entries', 'stream=channels',
        '-of', 'default=nw=1:nk=1', str(path)]))
    if channels not in (1, 2):
        raise ValueError(f'{path} 声道数异常')
    raw = subprocess.check_output([
        'ffmpeg', '-v', 'error', '-i', str(path), '-map', '0:a:0', '-ar', str(RATE), '-f', 'f32le', '-'])
    return np.frombuffer(raw, '<f4').astype(float).reshape(-1, channels)


def stereo(y):
    # 与 Web Audio 默认扬声器布局一致，单声道在左右声道等幅播放。
    return np.broadcast_to(y.reshape(len(y), -1), (len(y), 2))


def loudness(y):
    # 仅在计量时尾补静音，使靠近结尾的声音也进入完整的 400 ms 分析窗口。
    data = np.pad(stereo(y), ((0, round(.4 * RATE)), (0, 0)))
    result = subprocess.run([
        'ffmpeg', '-hide_banner', '-nostats', '-f', 'f32le', '-ar', str(RATE), '-ac', '2',
        '-i', 'pipe:0', '-af', 'ebur128', '-f', 'null', '-'],
        input=data.astype('<f4').tobytes(), stderr=subprocess.PIPE, check=True)
    return float(re.findall(rb'I:\s*(-?[\d.]+) LUFS', result.stderr)[-1])


def clip(y, target, label, **info):
    # 编码前统一留出峰值空间，播放增益还原原始比例，避免浮点解码超出 int16。
    scale = .95 / np.abs(y).max()
    encoded = pcm(y * scale) / 32767
    # 响度门限可能在调节后排除更多尾音，按实际播放电平复测并修正。
    gain = 1.
    for _ in range(4):
        delta = target - loudness(encoded * gain)
        if abs(delta) < .15:
            break
        gain *= 10**(delta / 20)
    return dict(**encode(y * scale), label=label, **info,
                raw=10**(RAW_DB / 20) / scale, matched=gain)


def build(fetch):
    directory = classic_dir()
    if directory is None:
        raise FileNotFoundError('需要运行包的活动资源快照作为原版对照')
    manifest = json.loads((HERE / 'round4.json').read_text(encoding='utf-8'))
    rows = []
    for name, (title, at, target) in CUES.items():
        clips = [clip(read_classic(directory / f'{name}.wav'), target, '原版')]
        for item in manifest[name]:
            clips.append(clip(source(item, fetch), target, item['label'],
                              author=item['author'], page=item['page'], title=item['title']))
        rows.append(dict(name=name, title=title, at=at, clips=clips))
    template = (HERE / 'round4.html').read_text(encoding='utf-8')
    data = json.dumps(rows, ensure_ascii=False, separators=(',', ':')).replace('<', '\\u003c')
    DEST.mkdir(parents=True, exist_ok=True)
    (DEST / 'index.html').write_text(template.replace('/* CLIPS */ []', data), encoding='utf-8')
    print(DEST / 'index.html')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--fetch', action='store_true', help='下载缺少的 CC0 预览并校验')
    build(parser.parse_args().fetch)
