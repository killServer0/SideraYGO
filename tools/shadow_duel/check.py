"""用隔离脚本证明跨事件保留了 Lua 状态，并检查视角、局间及整组校验边界。"""
import argparse
import base64
import json
import struct
import tempfile
from pathlib import Path

from compare import Worker


CARD = 19162134
SCRIPT = """
function c19162134.initial_effect(c)
    local hits=0
    local e=Effect.CreateEffect(c)
    e:SetType(EFFECT_TYPE_FIELD+EFFECT_TYPE_CONTINUOUS)
    e:SetRange(LOCATION_FZONE)
    e:SetCode(EVENT_DAMAGE)
    e:SetOperation(function(e,tp,eg,ep,ev)
        hits=hits+1
        if hits==2 then Duel.Draw(tp,1,REASON_EFFECT) end
    end)
    c:RegisterEffect(e)
end
"""


def encode(*packets):
    return base64.b64encode(b"".join(struct.pack("<I", len(p)) + p for p in packets)).decode()


def check(folder, binaries):
    active = json.loads((folder / "active.json").read_text(encoding="utf-8-sig"))
    root = folder / "versions" / active["snapshot"]
    start = bytes.fromhex("040005401f0000401f000028000f0028000f00")
    turn = bytes.fromhex("2801")
    phase = bytes.fromhex("290400")
    field = bytes([50]) + struct.pack("<II", CARD, 0) + bytes.fromhex("0008050100000000")
    damage = bytes.fromhex("5b00e8030000")
    draw = bytes.fromhex("5a000100000000")
    init = [start, turn, phase, field]
    with tempfile.TemporaryDirectory() as tmp:
        script = Path(tmp) / "expansions" / "script" / f"c{CARD}.lua"
        script.parent.mkdir(parents=True)
        script.write_text(SCRIPT, encoding="utf-8")
        for mode in ("baseline", "ondemand", "continuous", "disclosures"):
            child = Worker([binaries / "predict.exe", root, tmp, mode])
            try:
                # 第一次伤害没有抽卡。相邻两次伤害由不同的结算时点分隔。
                twice = [*init, damage, b"\x03", damage]
                r = child.request(encode(*twice, draw))
                assert r["status"] == 0 and r["trials"] == 1, r
                assert r["draws"][0]["source"] == (CARD if mode in ("continuous", "disclosures") else 0), r
                if mode in ("continuous", "disclosures"):
                    assert r["accepted"] == 1 and r["starts"] == 1, r
                # 同一进程下一局必须是干净的。额外抽卡必须撤回首条判定。
                for seq in ([*init, damage, draw], [*twice, draw, draw]):
                    r = child.request(encode(*seq))
                    assert r["status"] == 0 and r["draws"] and not any(d["source"] for d in r["draws"]), r
                invalid = bytes.fromhex("5a0101") + struct.pack("<I", CARD)
                assert child.request(encode(*init, invalid))["status"] == 34
                # 同一环里侧特召后公开，又在结算前离场。只允许使用当时确实收到的公开消息。
                bird, monster = 42141493, 1855886
                def card(msg, code, loc):
                    return bytes([msg]) + struct.pack("<I", code) + bytes.fromhex(loc)
                seq = [start, turn, phase, card(50, bird, "000000000010000100000000"),
                       card(70, bird, "00100000000200") + struct.pack("<IB", bird * 16, 1),
                       b"\x47\x01", b"\x48\x01", b"\x49\x01", b"\x4a",
                       card(50, 32807846, "000000000108000100000000"),
                       card(70, 32807846, "010800000108000000000001"),
                       b"\x47\x01", b"\x48\x01", card(50, 0, "010127000104000800080000"),
                       card(62, 0, "01040008"), b"\x3f"]
                reveal = bytes.fromhex("1f000001") + struct.pack("<I", monster) + bytes.fromhex("010400")
                end = [card(50, monster, "010400080110000140000000"), b"\x49\x01", draw]
                for shown in ([], [reveal]):
                    r = child.request(encode(*seq, *shown, *end))
                    assert r["status"] == 0 and r["trials"] == 1, r
                    expected = bird if mode == "disclosures" and shown else 0
                    assert r["draws"][0]["source"] == expected, r
                print(mode, "OK")
            finally:
                child.close()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bin", type=Path, required=True)
    parser.add_argument("--resources", type=Path, required=True)
    args = parser.parse_args()
    check(args.resources, args.bin)
