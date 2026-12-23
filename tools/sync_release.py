"""本机签名后的同步步骤，由 publish-release.ps1 调用。"""
import base64
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import time
from urllib.request import Request, urlopen
import uuid

from tools import gitee_release as gitee
from tools.release_site import FEED, SETUP, digest, verify_version

REPO = "srds-labs/SideraYGO"
ORIGIN = "https://ygo.xyk.one"
UPDATES = ORIGIN + "/sidera/updates/"
SITE = ORIGIN + "/tools/sidera/"
REMOTE = "/srv/sidera-updates"


def gh(*args):
    return subprocess.check_output(["gh", *args], encoding="utf-8").strip()


def api(path, *args):
    return json.loads(gh("api", f"repos/{REPO}/{path}", *args))


def fetch(url):
    with urlopen(url, timeout=120) as response:
        return response.read()


def verify_url(url, sha):
    if hashlib.sha256(fetch(url)).hexdigest() != sha:
        raise ValueError("公网文件校验失败 " + url)


def verify_live(build, feed_hash, exe_hash, size):
    verify_url(UPDATES + FEED, feed_hash)
    with urlopen(Request(SITE + SETUP, method="HEAD"), timeout=20) as response:
        if (response.headers.get("ETag", "").strip('"').lower() != exe_hash or
                int(response.headers["Content-Length"]) != size):
            raise ValueError("官网首装包未同步")
    if f"github.com/{REPO}/releases/tag/build-{build}\"".encode() not in fetch(SITE):
        raise ValueError("下载页未同步")


def draft(tag, commit, files, body):
    # 同构建只允许补传缺失附件，不覆盖任何已有附件或标签。
    releases = api("releases?per_page=100")
    release = next((r for r in releases if r["tag_name"] == tag), None)
    tags = api("git/matching-refs/tags/" + tag)
    for ref in tags:
        if ref["ref"] == "refs/tags/" + tag and ref["object"]["sha"] != commit:
            raise ValueError("已有标签指向其他提交")
    if release is None:
        release = api("releases", "--method", "POST", "-f", "tag_name=" + tag, "-f",
                      "target_commitish=" + commit, "-f", "name=Sidera YGO · Build " + tag[6:],
                      "-f", "body=" + body, "-F", "draft=true")
    if release["target_commitish"] != commit or release["body"].replace("\r\n", "\n") != body or release["prerelease"]:
        raise ValueError("已有发行记录与本次内容不一致")
    path = "releases/" + str(release["id"])
    wanted = {p.name: "sha256:" + digest(p) for p in files}
    present = {a["name"]: a["digest"] for a in release["assets"]}
    if any(wanted.get(n) != h or h is None for n, h in present.items()):
        raise ValueError("同名附件不一致，保留原文件")
    missing = [str(p) for p in files if p.name not in present]
    if missing:
        if not release["draft"]:
            raise ValueError("已公开版本缺少附件")
        gh("release", "upload", tag, "-R", REPO, *missing)
    if {a["name"]: a["digest"] for a in api(path)["assets"]} != wanted:
        raise ValueError("GitHub 附件核对失败")
    return path, release["draft"]


def publish(root, build, commit):
    inputs = json.loads((root / "inputs.json").read_bytes())
    if (build < 14 or inputs["rehearsal"] is not False or inputs["sourceCommit"] != commit
            or inputs["build"] != build or not str(inputs["runId"]).isdigit()):
        raise ValueError("不是本次正式候选")
    previous = inputs["previousManifestSha256"].lower()
    verify_url(UPDATES + FEED, previous)
    assets = root / "assets"
    feed = assets / FEED
    payload = base64.b64decode(json.loads(feed.read_bytes())["manifest"], validate=True)
    manifest = json.loads(payload)
    if (payload != (root / "manifest.bin").read_bytes() or manifest["build"] != build
            or hashlib.sha256(payload).hexdigest() != inputs["manifestPayloadSha256"].lower()):
        raise ValueError("签名载荷与候选不符")
    exe = root / SETUP
    source = root / f"source-{build}.zip"
    exe_hash, feed_hash = digest(exe), digest(feed)
    if exe_hash != inputs["installerSha256"].lower() or digest(source) != inputs["sourceSha256"].lower():
        raise ValueError("源码或安装包与候选不符")
    version, tag = f"win-{build}", f"build-{build}"
    folder = assets / version
    verify_version(folder, manifest, feed_hash, exe_hash)
    files = [exe, feed, source, root / "inputs.json"]
    if build >= 15:
        if manifest.get("gitee") != gitee.PROJECT:
            raise ValueError("本版签名清单缺少正确的 Gitee 手动下载入口")
        gitee.verify_tag(build, commit)
        named = root / f"SideraYGO-Setup-Build-{build}.exe"
        if not named.exists():
            with named.open("xb") as output:
                output.write(exe.read_bytes())
        if digest(named) != exe_hash:
            raise ValueError("已有版本号附件与安装包不同")
        files.append(named)
    checksums = root / "SHA256SUMS.txt"
    checksums.write_bytes("".join(f"{digest(p)}  {p.name}\n" for p in files).encode())
    files.append(checksums)
    base = "https://github.com/" + REPO
    body = (f"Windows x64 · [官网]({SITE}) · [本版源码]({base}/tree/{commit}) · "
            f"[构建记录]({base}/actions/runs/{inputs['runId']})\n\n"
            f"{manifest['notes'].replace('• ', '- ')}\n\n"
            f"安装包 SHA-256 为 `{exe_hash}`。\n\n"
            f"```powershell\ngh attestation verify .\\{SETUP} -R {REPO} --source-digest {commit} "
            f"--signer-workflow {REPO}/.github/workflows/release.yml --deny-self-hosted-runners\n```")
    if build >= 15:
        body = f"Windows x64 · 下载 `{named.name}`。两个安装包内容相同，任选一个即可。\n\n" + body
    path, pending = draft(tag, commit, files, body)
    nonce = uuid.uuid4().hex
    remote = f"{REMOTE}/.stage-{build}-{nonce}"
    print("服务器清单备份", remote + "/previous.json", flush=True)

    def site(action):
        subprocess.run(["ssh", "-o", "BatchMode=yes", "server", "python3", "-", action, str(build),
                        nonce, previous, feed_hash, exe_hash], check=True,
                       input=Path(__file__).with_name("release_site.py").read_bytes())

    def upload(paths, destination):
        subprocess.run(["scp", "-q", "-o", "BatchMode=yes", *paths, f"server:{remote}/{destination}"], check=True)

    site("init")
    upload([feed], "")
    upload([folder / (c["name"] + ".zip") for c in manifest["components"]], version + "/")
    upload([folder / "installer" / n for n in (SETUP, "installer.json")], version + "/installer/")
    site("stage")
    for c in manifest["components"]:
        verify_url(UPDATES + version + "/" + c["name"] + ".zip", c["sha256"].lower())
    if pending:
        api(path, "--method", "PATCH", "-F", "draft=false", "-f", "make_latest=true")
    if api("git/ref/tags/" + tag)["object"]["sha"] != commit:
        raise ValueError("公开标签与源码提交不同")
    verify_url(f"{base}/releases/download/{tag}/{SETUP}", exe_hash)
    if build >= 15:
        verify_url(f"{base}/releases/download/{tag}/{named.name}", exe_hash)
        gitee.publish(build, commit, manifest["notes"], named, exe_hash)
    site("switch")
    try:
        for delay in (0, 5, 15):
            time.sleep(delay)
            try:
                verify_live(build, feed_hash, exe_hash, exe.stat().st_size)
                break
            except (OSError, ValueError):
                if delay == 15:
                    raise
    except Exception:
        site("rollback")
        verify_url(UPDATES + FEED, previous)
        raise
    print(f"{base}/releases/tag/{tag} · {SITE} · SHA-256 {exe_hash}")


if __name__ == "__main__":
    publish(Path(sys.argv[1]), int(sys.argv[2]), sys.argv[3])
