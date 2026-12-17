"""相同玩家消息、独立进程、逐条计分。只输出摘要，不落盘消息流和牌表。"""
import argparse
import concurrent.futures
import hashlib
import json
from pathlib import Path
import subprocess
import threading
import time


class Worker:
    def __init__(self, args):
        self.args = args
        self.child = None

    def close(self):
        if self.child:
            self.child.stdin.close()
            try:
                self.child.wait(3)
            except subprocess.TimeoutExpired:
                self.child.kill()
                self.child.wait()
            self.child.stdout.close()
            self.child = None

    def request(self, line):
        if not self.child:
            self.child = subprocess.Popen(
                self.args, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        child = self.child
        timer = threading.Timer(20, child.kill)
        timer.start()
        try:
            child.stdin.write(line.encode("utf-8") + b"\n")
            child.stdin.flush()
            result = json.loads(child.stdout.readline())
        except (OSError, ValueError):
            self.close()
            return {"status": -1}
        finally:
            timer.cancel()
        if result.pop("restart", False):
            self.close()
        return result


def compare(games, args):
    # 历史脚本读取器用绝对路径校验资源根，不能把相对目录传给它。
    folder = args.resources.resolve()
    cfg = json.loads((folder / "active.json").read_text(encoding="utf-8-sig"))
    root = folder / "versions" / cfg["snapshot"]
    pre = folder / "super-pre" / cfg["superPreSnapshot"]
    legacy = folder / "replay-scripts" / cfg["replaySnapshot"]
    judges = {mode: Worker([args.bin / "capture.exe", root, pre, folder / "user", mode, legacy])
              for mode in ("current", "formal", "legacy")}
    modes = ("baseline", "continuous", "ondemand") if not args.disclosures else ("disclosures",)
    probes = {k: Worker([args.bin / "predict.exe", root, pre, k]) for k in modes}
    try:
        for key, path in games:
            row = {"hash": key}
            for mode, judge in judges.items():
                game = judge.request(str(path))
                row.update(status=game["status"], mode=mode)
                if game["status"] in (0, 12, 99):
                    break
            if row["status"]:
                yield row
                continue
            truth = game["draws"]
            if any(d["actual"] < 0 for d in truth):
                yield dict(row, status=37)
                continue
            row.update(win=game["win"], draws=truth)
            for side in ("a", "b"):
                # 子进程仅得到该玩家的有序消息，不含 seed、真实来源、录像路径或对方回复。
                stream = game[side]
                names = list(probes)
                if (int(key[-1], 16) % 2 == 1) == (side == "b"):
                    names.reverse()
                for name in names:
                    view = probes[name].request(stream)
                    draws = view.pop("draws", [])
                    if not view["status"] and (len(draws) != len(truth) or
                            any((t["n"], t["p"]) != (d["n"], d["p"]) for t, d in zip(truth, draws))):
                        view["status"] = 38
                    row.setdefault(name, {})[side] = view
                    if view["status"]:
                        continue
                    for t, d in zip(truth, draws):
                        t.setdefault(name, {})[side] = d["source"]
                        if d.get("trial"):
                            t.setdefault("trials", {})[side] = True
                        if d.get("early"):
                            t.setdefault("early", {})[side] = True
                        t["turn"] = d["turn"]
            yield row
    finally:
        for w in (*judges.values(), *probes.values()):
            w.close()


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bin", type=Path, required=True)
    parser.add_argument("--resources", type=Path, required=True)
    parser.add_argument("--sample", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--jobs", type=int, default=4)
    parser.add_argument("--limit", type=int)
    parser.add_argument("--disclosures", action="store_true", help="单独复测利用同一环后续公开信息的持续版")
    options = parser.parse_args()
    games = []
    if options.sample.is_dir():
        games = [(digest(p), p.resolve()) for p in sorted(options.sample.glob("*.yrp"))]
    else:
        for row in json.loads(options.sample.read_bytes()):
            path = options.sample.parent / "anonymous" / (row["hash"] + ".yrp")
            if digest(path) != row["anonymous"]:
                raise ValueError("样本校验失败")
            games.append((row["hash"], path.resolve()))
    games = games[:options.limit]
    if not games or len(set(k for k, _ in games)) != len(games) or options.jobs < 1:
        raise ValueError("检查样本数量、唯一性及并发数")
    start = time.monotonic()
    lock = threading.Lock()
    count = 0
    with options.output.open("x", encoding="utf-8") as out:
        def run(part):
            nonlocal count
            for row in compare(part, options):
                with lock:
                    out.write(json.dumps(row, separators=(",", ":")) + "\n")
                    out.flush()
                    count += 1
                    if count % 250 == 0 or count == len(games):
                        print(count, round(time.monotonic() - start, 2), flush=True)

        with concurrent.futures.ThreadPoolExecutor(options.jobs) as pool:
            list(pool.map(run, (games[i::options.jobs] for i in range(options.jobs))))


if __name__ == "__main__":
    main()
