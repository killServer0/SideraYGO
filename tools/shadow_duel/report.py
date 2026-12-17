"""按相同可回放集合比较每次抽卡，单独列出未完成、误标、修复和退化。"""
import argparse
from collections import Counter
import csv
import json
from pathlib import Path
from statistics import median

MODES = ("baseline", "continuous", "ondemand")
LABELS = ("现有快照，按相同节点同步", "持续运行", "仅抽卡时建场")


def pct(a, b):
    return f"{a / b:.5%}" if b else "—"


def score(rows, sample):
    keys = {r["hash"] for r in rows}
    if len(keys) != len(rows):
        raise ValueError("重复录像")
    if sample is not None and (keys != {r["hash"] for r in sample} or len(rows) != len(sample)):
        raise ValueError("尚未跑完或样本不一致")
    passed = [x for x in rows if not x["status"]]
    failures = Counter(x["status"] for x in rows if x["status"])
    rejected = Counter(x[k][s]["status"] for x in passed for k in MODES for s in "ab" if x[k][s]["status"])
    valid = [x for x in passed if not any(x[k][s]["status"] for k in MODES for s in "ab")]
    for x in valid:
        for side in "ab":
            assert len({x[k][side]["trials"] for k in MODES}) == 1
            assert x["baseline"][side]["checkpoints"] == x["continuous"][side]["checkpoints"]
    draws = [(x, i, d) for x in valid for i, d in enumerate(x["draws"], 1)]
    effects = [(x, i, d) for x, i, d in draws if d["actual"] > 0]
    normal = 2 * (len(draws) - len(effects))
    n = len(effects) * 2
    sources = {d["actual"] for _, _, d in effects}
    wins = sum(x["win"] for x in valid)
    lines = [
        "# 影子决斗对照结果", "",
        f"取样 {len(rows):,} 局，完整核心可回放 {len(passed):,} 局，三个模式均完成双视角比对 {len(valid):,} 局。"
        f"其中 {wins:,} 局收到胜负，其余只计录像实际记录的部分。",
        "",
        f"无法回放 {sum(failures.values()):,} 局，状态分布为 {dict(failures)}。"
        f"回放成功但任一模式无法完成双视角比对的有 {len(passed) - len(valid)} 局，异常视角分布为 {dict(rejected)}。"
        "11 表示核心拒绝回应，14 表示核心或脚本报错，1039 表示额外卡组洗牌消息无法应用，-1 表示子进程未正常返回。",
        "",
        f"共 {len(effects):,} 次效果抽卡，{len(sources):,} 个来源卡号。每次抽多张只计一次，分别核对两名玩家的视角，共 {n:,} 条。"
        f"另有 {normal:,} 条起手及常规抽卡。", "",
        "|模式|来源正确|漏标|错标|正确率|起手或常规误标|",
        "|---|---:|---:|---:|---:|---:|",
    ]
    metrics = []
    for label, mode in zip(LABELS, MODES):
        missed = sum(not d[mode][s] for _, _, d in effects for s in "ab")
        wrong = sum(d[mode][s] not in (0, d["actual"]) for _, _, d in effects for s in "ab")
        extra = sum(d[mode][s] != 0 for _, _, d in draws if not d["actual"] for s in "ab")
        correct = n - missed - wrong
        lines.append(f"|{label}|{correct:,}|{missed}|{wrong}|{pct(correct, n)}|{extra}|")
        views = [x[mode][s] for x in valid for s in "ab"]
        total = Counter()
        for view in views:
            total.update(view)
        metrics.append((label, total, median(v["us"] for v in views) / 1000))
    differences = []
    change = Counter()
    for x, i, d in draws:
        for s in "ab":
            results = [d[k][s] for k in MODES]
            actual = d["actual"]
            if all(v == actual for v in results):
                continue
            old, new, _ = results
            tag = ("共同未命中" if new != actual else "仅按需未命中") if old == new else (
                "改善" if new == actual else "退化" if old == actual else "均未命中")
            change[tag] += 1
            differences.append((x["hash"], i, d["turn"], s, d["p"], d["n"], actual, *results, tag,
                                int(d.get("trials", {}).get(s, False)), int(d.get("early", {}).get(s, False))))
    lines.extend(["", f"相对于现有方案，持续版多认对 {change['改善']} 条，少认对 {change['退化']} 条。"
                  f"差异共涉及 {len({r[0] for r in differences})} 局。", "",
                  "## 运行开销", "",
                  "|模式|建场次数|平均每局单视角耗时|单视角中位数|每次收到需试算的抽卡后平均计算耗时|",
                  "|---|---:|---:|---:|---:|"])
    for label, total, mid in metrics:
        avg = total["us"] / (2000 * len(valid))
        trial = total["trialUs"] / (1000 * max(1, total["trials"]))
        lines.append(f"|{label}|{total['starts']:,}|{avg:.2f} ms|{mid:.2f} ms|{trial:.3f} ms|")
    total = metrics[1][1]
    early = [(d, s) for _, _, d in effects for s in "ab" if d.get("early", {}).get(s)]
    trials = [(d, s) for _, _, d in effects for s in "ab" if d.get("trials", {}).get(s)]
    exact = sum(d["continuous"][s] == d["actual"] for d, s in early)
    lines.extend(["", f"双方视角共 {total['checkpoints']:,} 个同步节点。持续版提前执行 {total['previews']:,} 组事件，"
                  f"有 {total['breaks']:,} 次模拟未能执行完，遇到结果不符等情况主动重新试算 {total['retries']:,} 次。"
                  f"实际进入影子引擎的 {total['trials']:,} 组抽卡中，{total['accepted']:,} 组在收到抽卡前已算出匹配首条玩家及张数的候选。"
                  f"按单条效果抽卡计，需试算 {len(trials):,} 条，提前给出候选 {len(early):,} 条，最终与真值一致 {exact:,} 条。",
                  "",
                  "计时包含单视角状态更新、记录及引擎运算，排除录像解码、进程启动和输入输出。"
                  "相同节点同步用于控制变量，实际客户端会合并相邻刷新。按需版只在需要试算时建场，用于对照。"
                  "测试为本机并发离线回放，耗时不是线上延迟。"])
    return "\n".join(lines) + "\n", differences


def follow_up(rows, retest):
    """仅使用首轮有效、复测逐条对齐的局，明确列出未能复现的数量。"""
    reference = {x["hash"]: x for x in rows if not x["status"] and
                 all(not x[k][side]["status"] for k in MODES for side in "ab")}
    updated = {x["hash"]: x for x in retest}
    if len(updated) != len(retest) or updated.keys() != {x["hash"] for x in rows}:
        raise ValueError("复测清单与对照组不一致")

    def signature(row):
        return [(t["turn"], t["p"], t["n"], t["actual"]) for t in row["draws"]]

    matched = n = missed = wrong = normal = improved = worse = 0
    for key, original in reference.items():
        current = updated[key]
        if current["status"] or any(current["disclosures"][s]["status"] for s in "ab"):
            continue
        if signature(original) != signature(current):
            continue
        matched += 1
        for t, u in zip(original["draws"], current["draws"]):
            for side in "ab":
                code = u["disclosures"][side]
                actual = t["actual"]
                if not actual:
                    normal += bool(code)
                    continue
                n += 1
                missed += not code
                wrong += code not in (0, actual)
                improved += code == actual and t["continuous"][side] != actual
                worse += code != actual and t["continuous"][side] == actual
    return (f"\n## 加入同环公开信息后的复测\n\n首轮有效的 {len(reference):,} 局中，"
            f"{matched:,} 局逐条对齐，未对齐 {len(reference)-matched} 局。"
            f"按双视角共 {n:,} 条效果抽卡记录，漏标 {missed} 条，错标 {wrong} 条，"
            f"正确率 {pct(n-missed-wrong, n)}。常规抽卡及起手误标 {normal} 条。"
            f"相对持续版改善 {improved} 条，退化 {worse} 条。此项为观察差异后的回归结果。\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("results", type=Path)
    parser.add_argument("--sample", type=Path)
    parser.add_argument("--retest", type=Path, help="用 --disclosures 生成的复测结果")
    args = parser.parse_args()
    rows = list(map(json.loads, args.results.read_bytes().splitlines()))
    sample = json.loads(args.sample.read_bytes()) if args.sample else None
    report, diffs = score(rows, sample)
    if args.retest:
        report += follow_up(rows, list(map(json.loads, args.retest.read_bytes().splitlines())))
    args.results.with_suffix(".md").write_text(report, encoding="utf-8")
    with args.results.with_suffix(".csv").open("w", encoding="utf-8-sig", newline="") as out:
        w = csv.writer(out)
        w.writerow(["录像哈希", "抽卡序号", "回合", "视角", "玩家", "数量", "真实来源", "快照", "持续", "按需",
                    "差异", "需试算", "已提前推算"])
        w.writerows(diffs)
    print(report)


if __name__ == "__main__":
    main()
