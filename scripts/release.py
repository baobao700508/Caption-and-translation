#!/usr/bin/env python3
"""Validate one source tree and publish one canonical, traceable macOS bundle."""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parent.parent
INSTALLED = Path("/Applications/LiveCaption.app")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def source_manifest():
    paths = [ROOT / name for name in ("Package.swift", "Package.resolved", "AGENTS.md")]
    for name in ("Sources", "Tests", "Resources", "scripts"):
        paths.extend(p for p in (ROOT / name).rglob("*")
                     if p.is_file() and "__pycache__" not in p.parts and p.name != ".DS_Store")
    return {str(p.relative_to(ROOT)): digest(p) for p in sorted(paths)}


def info(app):
    return plistlib.loads((app / "Contents/Info.plist").read_bytes())


def run(command, log=None, env=None, timeout=None):
    if log:
        print(f"执行：{' '.join(map(str, command))}；日志：{log}", flush=True)
        with log.open("w") as stream:
            subprocess.run(command, cwd=ROOT, env=env, stdout=stream,
                           stderr=subprocess.STDOUT, check=True, timeout=timeout)
    else:
        subprocess.run(command, cwd=ROOT, env=env, check=True, timeout=timeout)


def running_apps():
    result = subprocess.check_output(["ps", "-axo", "pid=,command="], text=True)
    return [line.strip() for line in result.splitlines()
            if line.strip().endswith("/Contents/MacOS/LiveCaption")]


def install_applications(canonical, archive, evidence, stamp):
    """顺带更新「应用程序」中已安装的副本；失败或需要等待都不影响发布结果。"""
    if not INSTALLED.exists():
        return f"{INSTALLED} 不存在，未安装；需要时从 GitHub Release 安装。"
    # 复制一份独立暂存，后台等待期间再次发布也不会改到这次要安装的文件
    staged = ROOT / "Releases" / f".install-{stamp}" / "LiveCaption.app"
    log = evidence / "install.log"
    try:
        staged.parent.mkdir()
        run(["ditto", str(canonical), str(staged)])
    except Exception as error:
        shutil.rmtree(staged.parent, ignore_errors=True)
        return f"未能准备「应用程序」更新（{error}），发布不受影响。"
    command = [sys.executable, str(ROOT / "scripts/install-applications.py"), str(staged), str(INSTALLED), str(archive)]
    try:
        # 先立即尝试；正在运行时安装脚本不等待，直接返回 3
        run(command + ["--now"], log)
        return log.read_text().strip()
    except subprocess.CalledProcessError as error:
        if error.returncode != 3:
            return f"未能更新 {INSTALLED}，发布不受影响；查看 {log}"
    with log.open("a") as stream:
        subprocess.Popen(command, cwd=ROOT, stdin=subprocess.DEVNULL, stdout=stream,
                         stderr=subprocess.STDOUT, start_new_session=True)
    return f"{INSTALLED} 正在运行，退出后由后台自动替换；日志：{log}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--activate", action="store_true", help="验证后打开本地构建包；日常安装请使用 GitHub Release")
    parser.add_argument("--archive-legacy", action="store_true", help="归档 dist 内独立旧包")
    args = parser.parse_args()
    os.chdir(ROOT)
    releases = ROOT / "Releases"
    releases.mkdir(exist_ok=True)
    with (releases / ".publish.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise SystemExit("另一个发布任务正在运行，未修改现有 App。")
        source = plistlib.loads((ROOT / "Resources/Info.plist").read_bytes())
        version, build = source["CFBundleShortVersionString"], source["CFBundleVersion"]
        if not build.isdecimal():
            raise SystemExit("正式 build 必须是递增整数，请只修改 Resources/Info.plist。")
        previous = releases / "current.json"
        if previous.exists() and int(build) <= int(json.loads(previous.read_text())["build"]):
            raise SystemExit("build 未递增，拒绝覆盖现有正式版本。")
        stamp = time.strftime("%Y%m%d-%H%M%S")
        evidence = ROOT / "TestResults" / f"release-{version}-{build}-{stamp}"
        evidence.mkdir(parents=True)
        before = source_manifest()
        (evidence / "source-manifest.json").write_text(json.dumps(before, indent=2) + "\n")
        env = os.environ.copy()
        env.setdefault("LIVECAPTION_BUILD_PATH", ".build-selected-toolchain")
        sat_python = Path.home() / "Library/Application Support/LiveCaption/SaT/runtime/bin/python3"
        if sat_python.exists():
            env["LIVECAPTION_SAT_TEST_PYTHON"] = str(sat_python)
        run(["bash", "scripts/check.sh"], evidence / "checks.log", env)
        with tempfile.TemporaryDirectory(prefix=".stage-", dir=releases) as stage:
            app = Path(stage) / "LiveCaption.app"
            env["LIVECAPTION_APP_PATH"] = str(app)
            run(["bash", "scripts/build.sh"], evidence / "build.log", env)
            run(["codesign", "--verify", "--deep", "--strict", str(app)])
            if running_apps():
                raise SystemExit("仍有 LiveCaption 实例运行，未开始界面检查或替换文件。")
            # Execute the copied bundle directly, preserving its exact signed
            # executable. InterfaceSmoke disables preference writes and capture.
            check_app = Path(stage) / "InterfaceCheck.app"
            run(["ditto", str(app), str(check_app)])
            result = evidence / "interface.json"
            run([str(check_app / "Contents/MacOS/LiveCaption"), "--verify-interface",
                 str(result), "--verification-exit"], evidence / "interface.log", timeout=90)
            if not json.loads(result.read_text()).get("success"):
                raise SystemExit(f"原生界面检查失败，未发布；查看 {result}")
            if digest(check_app / "Contents/MacOS/LiveCaption") != digest(app / "Contents/MacOS/LiveCaption"):
                raise SystemExit("测试程序与待发布程序不一致，未发布。")
            if source_manifest() != before:
                raise SystemExit("验证期间源码发生变化，未发布；请合并后重新运行。")
            if running_apps():
                raise SystemExit("仍有 LiveCaption 实例运行，未替换文件；退出后重新发布。")
            actual = info(app)
            if (actual["CFBundleShortVersionString"], actual["CFBundleVersion"]) != (version, build):
                raise SystemExit("源码与构建版本不一致，未发布。")
            canonical = ROOT / "dist/LiveCaption.app"
            archive = releases / "Archive" / stamp
            archive.mkdir(parents=True)
            archived = []
            if canonical.exists():
                old = info(canonical)
                destination = archive / f"LiveCaption-{old['CFBundleShortVersionString']}-{old['CFBundleVersion']}.app"
                canonical.rename(destination)
                archived.append(str(destination))
            canonical.parent.mkdir(exist_ok=True)
            try:
                app.rename(canonical)
            except BaseException:
                if archived:
                    Path(archived[0]).rename(canonical)
                raise
            if args.archive_legacy:
                for old in sorted(canonical.parent.glob("*.app")):
                    if old != canonical:
                        destination = archive / old.name
                        old.rename(destination)
                        archived.append(str(destination))
            manifest = {"version": version, "build": build, "published_at": stamp,
                        "app_path": str(canonical),
                        "binary_sha256": digest(canonical / "Contents/MacOS/LiveCaption"),
                        "source_manifest": str(evidence / "source-manifest.json"),
                        "checks_log": str(evidence / "checks.log"), "interface_result": str(result),
                        "archived_apps": archived,
                        "included": ["Sparkle signed updates from GitHub Release", "Applications installation independent of the source tree"]}
            (evidence / "release.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
            pending_manifest = releases / ".current.json.tmp"
            pending_manifest.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
            pending_manifest.replace(previous)
            installation = install_applications(canonical, archive, evidence, stamp)
            if args.activate:
                run(["open", str(canonical)])
                for _ in range(40):
                    if any(line.endswith(str(canonical / "Contents/MacOS/LiveCaption")) for line in running_apps()):
                        break
                    time.sleep(.25)
                else:
                    raise SystemExit("发布完成，但尚未确认新进程启动。")
            print(f"已发布 {version}（build {build}）：{canonical}\n发布记录：{previous}\n{installation}", flush=True)


if __name__ == "__main__":
    main()
