"""将同秒保存的旧比赛录像改成开局时间 + G 编号，默认只预览。"""
import argparse
from collections import Counter, defaultdict
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
import re
from uuid import uuid4

from replay_log.format import Replay

STAMP = "%Y-%m-%d %H-%M-%S"
NAME = re.compile(r"(\d{4}-\d\d-\d\d \d\d-\d\d-\d\d)(?: \((\d+)\))?\.yrp")


def plan(folder):
    groups = defaultdict(list)
    for path in folder.iterdir():
        match = NAME.fullmatch(path.name)
        if match:
            groups[match[1]].append((int(match[2] or 1), path))
    for stamp, files in sorted(groups.items()):
        if len(files) < 2:
            continue
        files.sort()
        if [n for n, _ in files] not in ([1, 2], [1, 2, 3]):
            continue
        batch, previous, players = [], 0, None
        match_id = str(uuid4())
        try:
            saved = datetime.strptime(stamp, STAMP).timestamp()
            for n, source in files:
                if source.is_symlink() or not source.is_file():
                    break
                replay = Replay.read(source)
                pair = sorted(name.strip() for name in replay.players)
                if not pair[0] or pair[0] == pair[1] or (players and pair != players):
                    break
                players = pair
                data = source.read_bytes()
                if b"SIDGAME1" in data:
                    break
                start = int.from_bytes(data[20:24], "little")
                if not previous < start <= saved or saved - start > 4 * 3600:
                    break
                previous = start
                target = datetime.fromtimestamp(start).strftime(STAMP) + f" G{n}.yrp"
                if os.path.lexists(folder / target):
                    break
                batch.append(dict(old=source.name, new=target, match=match_id, game=n,
                                  started=start, sha256=hashlib.sha256(data).hexdigest()))
            if len(batch) == len(files):
                yield batch
        except (ValueError, OSError, OverflowError):
            continue


def migrate(folder, apply=False):
    batches = list(plan(folder))
    targets = Counter(item["new"] for batch in batches for item in batch)
    entries = [item for batch in batches if all(targets[i["new"]] == 1 for i in batch)
               for item in batch]
    if not entries or not apply:
        return entries
    if os.name != "nt":
        raise OSError("仅在 Windows 上执行不覆盖的重命名")
    manifest = folder / "replay-matches.json"
    if manifest.is_symlink():
        raise OSError("索引不能为链接")
    old = json.loads(manifest.read_text(encoding="utf-8")) if manifest.exists() else []
    if not isinstance(old, list):
        raise ValueError("旧比赛索引格式不正确")
    tmp = folder / f".{uuid4()}.tmp"
    tmp.write_text(json.dumps(old + entries, ensure_ascii=False, indent=2), encoding="utf-8")
    moved = []
    try:
        for item in entries:
            source, target = folder / item["old"], folder / item["new"]
            if source.is_symlink() or hashlib.sha256(source.read_bytes()).hexdigest() != item["sha256"]:
                raise OSError("录像已变更")
            source.rename(target)
            moved.append((source, target))
            if hashlib.sha256(target.read_bytes()).hexdigest() != item["sha256"]:
                raise OSError("改名后校验失败")
        tmp.replace(manifest)
    except BaseException:
        for source, target in reversed(moved):
            target.rename(source)
        raise
    return entries


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("replay", type=Path)
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    result = migrate(args.replay, args.apply)
    for item in result:
        print(item["old"], "->", item["new"])
    print("已改名" if args.apply else "预览", len({i["match"] for i in result}), "场", len(result), "份")
