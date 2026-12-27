"""只合成测试对局，不读取本机录像、用户配置或 QQ 消息。"""
import argparse
import ctypes
import hashlib
import json
import lzma
import os
from pathlib import Path
import struct
import subprocess
import tempfile
import time


def words(*values):
    return struct.pack("<" + "I" * len(values), *values)


def recording(modern=True, *, events=False):
    names = b"".join(n.encode("utf-16le").ljust(40, b"\0") for n in ("先攻", "后攻"))
    if not modern:
        # 与 engine_test.cpp 的手坑费用回归共用局面。提取红色重启连锁的动画和原版音效。
        body = names + words(8000, 2, 1, 5 << 16, 3, 89631139, 23002292, 36584821, 0,
                             3, 89631139, 89631139, 10045475, 0)
        for action in [0, "000402", -1, -1, -1, 0, "010802", "0100", 0, "000802"]:
            raw = bytes.fromhex(action) if isinstance(action, str) else struct.pack("<i", action)
            body += bytes([len(raw)]) + raw
        return words(0x31707279, 0x1362, 16, 12345, len(body), 0, 0, 0) + body

    # 第二回合无牌可抽。含聊天尾段，但成片必须没有聊天。
    deck = (89631139, 46986414, 54652250, 89631139, 89631139)
    body = names + words(8000, 5, 1, 5 << 16) + words(5, *deck, 0) * 2
    body += b"\x04" + words(7) + b"\x04" + words(0xffffffff)
    if events:
        body += b"\x00"  # 标准响应不完整，只有经过校验的事件流才能还原
    packed = lzma.compress(body, format=lzma.FORMAT_ALONE,
                           filters=[dict(id=lzma.FILTER_LZMA1, dict_size=1 << 20)])
    base = (words(0x32707279, 0x1362, 17, 12345, len(body), 0) + packed[:5] + bytes(3)
            + words(*range(12345, 12353), 0, 0, 0, 0) + packed[13:])
    if events:
        frames = [bytes.fromhex("040005401f0000401f00000500000005000000")]
        frames.extend(bytes([90, side, 5]) + words(*reversed(deck)) for side in [0, 1])
        frames.extend(bytes.fromhex(s) for s in ("2800", "290400", "2801", "290100", "050002"))
        raw = b"".join(words(len(f)) + f for f in frames)
        zstd = ctypes.CDLL("libzstd.so.1")
        out = ctypes.create_string_buffer(1024)
        zstd.ZSTD_compress.restype = ctypes.c_size_t
        length = zstd.ZSTD_compress(out, len(out), raw, len(raw), 3)
        assert 0 < length <= len(out)
        data = out.raw[:length]
        marker = b"SIDEVT01"
        payload = marker + data + hashlib.sha256(base + data).digest()
        base += payload + words(len(payload)) + marker
    chat = b'[[1,0,40,1,0,0,"SYNTHETIC_CHAT"]]'
    return base + chat + words(len(chat)) + b"SIDCHAT1"


def inspect(video, expected_frames):
    info = json.loads(subprocess.check_output([
        "ffprobe", "-v", "error", "-show_streams", "-of", "json", video]))
    picture, audio = info["streams"]
    assert (picture["codec_name"], picture["pix_fmt"], picture["avg_frame_rate"]) == ("h264", "yuv420p", "30/1")
    assert (picture["width"], picture["height"]) == (1280, 720)
    assert audio["codec_name"] == "aac" and audio["sample_rate"] == "48000"
    duration = float(picture["duration"])
    assert abs(duration - float(audio["duration"])) < 0.04
    assert abs(duration - expected_frames / 30) < 0.04
    assert 0 < video.stat().st_size <= 28_000_000
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-xerror", "-i", video, "-f", "null", "-"], check=True)
    sound = subprocess.check_output(["ffmpeg", "-nostdin", "-v", "error", "-i", video,
                                     "-vn", "-f", "s16le", "-"])
    assert any(sound), "未混入对局音效"
    print(f"{duration:.3f}s {video.stat().st_size} bytes", flush=True)


def check_cancel(command):
    proc = subprocess.Popen(command, start_new_session=True)
    try:
        def children(pid):
            try:
                return Path(f"/proc/{pid}/task/{pid}/children").read_text().split()
            except FileNotFoundError:
                return []
        for _ in range(200):
            encoding = [pid for render in children(proc.pid) for pid in children(render)
                        if Path(f"/proc/{pid}/comm").read_text().strip() == "ffmpeg"]
            if encoding:
                break
            time.sleep(.05)
        assert encoding and all(os.getpgid(int(pid)) == proc.pid for pid in encoding)
        proc.terminate()
        assert proc.wait(5) != 0
        try:
            os.killpg(proc.pid, 0)
        except ProcessLookupError:
            return
        raise AssertionError("取消后仍有存活的进程")
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()


def check(renderer, directory, events):
    src, video = directory / "test.yrp", directory / "test.mp4"
    command = [renderer, "--input", src, "--output", video, "--speed", "1.5"]
    for payload in [b"yrp1", bytes(2097153), b"not a replay"]:
        src.write_bytes(payload)
        assert subprocess.run(command).returncode and not video.exists()
    src.write_bytes(recording())
    check_cancel(command)
    assert set(directory.iterdir()) == {src}
    cases = [(recording(False), 152), (recording(), 138)]
    if events:
        cases.append((recording(events=True), None))
    for data, expected in cases:
        src.write_bytes(data)
        result = subprocess.check_output(command, text=True)
        print(result.strip(), flush=True)
        if expected is None:
            assert "steps=8 " in result
            expected = int(result.split("frames=")[1].split()[0])
        inspect(video, expected)
        digest = hashlib.sha256(video.read_bytes()).digest()
        assert subprocess.run(command).returncode
        assert digest == hashlib.sha256(video.read_bytes()).digest()
        assert src.read_bytes() == data and set(directory.iterdir()) == {src, video}
        video.unlink()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("renderer", type=Path)
    parser.add_argument("--events", action="store_true")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as temp:
        check(args.renderer.resolve(), Path(temp), args.events)
