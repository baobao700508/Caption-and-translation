#!/usr/bin/env python3
"""把发布脚本暂存的新版替换到「应用程序」：目标正在运行时等它退出，不强制退出。

用法：install-applications.py <暂存的 App> <目标 App> <旧版归档目录> [--now]
--now：目标正在运行时不等待，以退出码 3 结束并保留暂存，交由调用方转到后台。
其他情况暂存目录都会删除；已安装的版本不低于待安装版本时不替换。
"""
import fcntl
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parent.parent


def info(app):
    return plistlib.loads((app / "Contents/Info.plist").read_bytes())


def label(app):
    value = info(app)
    return f"{value['CFBundleShortVersionString']}（build {value['CFBundleVersion']}）"


def running(target):
    executable = str(target / "Contents/MacOS/LiveCaption")
    lines = subprocess.check_output(["ps", "-axo", "command="], text=True).splitlines()
    return any(line.strip().startswith(executable) for line in lines)


def wait_until_quit(target):
    if running(target):
        print(f"{target} 正在运行，退出后自动替换…", flush=True)
        while running(target):
            time.sleep(5)


def replace(staged, target, archive):
    current, new = int(info(target)["CFBundleVersion"]), int(info(staged)["CFBundleVersion"])
    if current >= new:
        print(f"已安装 {label(target)}，不低于待安装的 {label(staged)}，未替换。", flush=True)
        return
    # 先在同一目录完整复制并校验签名，再用改名完成替换，避免留下半个 App
    temporary = target.with_name(f".{target.stem}-{new}.installing.app")
    shutil.rmtree(temporary, ignore_errors=True)
    try:
        subprocess.run(["ditto", str(staged), str(temporary)], check=True)
        subprocess.run(["codesign", "--verify", "--deep", "--strict", str(temporary)], check=True)
    except BaseException:
        shutil.rmtree(temporary, ignore_errors=True)
        raise
    archive.mkdir(parents=True, exist_ok=True)
    old = info(target)
    previous = archive / f"installed-{old['CFBundleShortVersionString']}-{old['CFBundleVersion']}.app"
    shutil.move(str(target), str(previous))
    try:
        temporary.rename(target)
    except BaseException:
        shutil.move(str(previous), str(target))
        shutil.rmtree(temporary, ignore_errors=True)
        raise
    print(f"已更新 {target}：{label(target)}；旧版归档到 {previous}", flush=True)


def main():
    staged, target, archive = (Path(value) for value in sys.argv[1:4])
    immediate = "--now" in sys.argv[4:]
    keep_staged = False
    try:
        if not target.exists():
            print(f"{target} 不存在，跳过安装。", flush=True)
            return
        while True:
            if immediate and running(target):
                print(f"{target} 正在运行，未立即替换。", flush=True)
                keep_staged = True
                raise SystemExit(3)
            wait_until_quit(target)
            # 多个发布的后台任务可能同时等待；替换时串行，并在锁内再确认一次未运行
            with (ROOT / "Releases/.install.lock").open("a") as lock:
                fcntl.flock(lock, fcntl.LOCK_EX)
                if running(target):
                    continue
                replace(staged, target, archive)
                return
    finally:
        if not keep_staged:
            shutil.rmtree(staged.parent, ignore_errors=True)


if __name__ == "__main__":
    main()
