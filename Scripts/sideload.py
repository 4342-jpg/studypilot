#!/usr/bin/env python3
r"""
在 Windows 上安装/更新 StudyPilot（无 Mac 方案）。

流程：
  1. 用 Sideloadly 的 Apple ID 模式，把 GitHub Actions 编出来的未签名 IPA
     重新签名并装到连接的 iPhone（免费 Apple ID 也能用，7 天有效）。
  2. 自动刷新：Sideloadly 自带的 Daemon 在设备通过 USB/Wi-Fi 连着时自动续签。

用法：
  python Scripts/sideload.py                 # 交互式：粘贴 .ipa 路径或下载 URL
  python Scripts/sideload.py path\to\StudyPilot-unsigned.ipa
  python Scripts/sideload.py --download <url>

首次使用前：
  - 用 winget 安装 Sideloadly：winget install iOSGods.Sideloadly
  - 安装 Apple 官方的“web 版”iTunes（Apple Mobile Device 支持）：
    winget install Apple.iTunes   （需要管理员权限确认）
  - iPhone：设置 > 隐私与安全性 > 开发者模式 > 打开，重启后确认
  - iPhone：设置 > 通用 > VPN与设备管理 > 信任你的 Apple ID 证书
"""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import time
import urllib.request
from pathlib import Path


SIDELOADLY_CANDIDATES = [
    Path(os.environ.get("ProgramFiles", r"C:\Program Files")) / "Sideloadly" / "Sideloadly.exe",
    Path(os.environ.get("LOCALAPPDATA", "")) / "Programs" / "Sideloadly" / "Sideloadly.exe",
    Path(os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)")) / "Sideloadly" / "Sideloadly.exe",
]


def find_sideloadly() -> Path | None:
    exe = shutil.which("Sideloadly") or shutil.which("Sideloadly.exe")
    if exe:
        return Path(exe)
    for p in SIDELOADLY_CANDIDATES:
        if p.exists():
            return p
    # 注册表里找安装路径
    try:
        out = subprocess.run(
            ["reg", "query", r"HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall", "/s", "/f", "Sideloadly"],
            capture_output=True, text=True, timeout=20,
        ).stdout
        for line in out.splitlines():
            if "InstallLocation" in line and "REG_SZ" in line:
                loc = line.split("REG_SZ", 1)[1].strip()
                if loc:
                    cand = Path(loc) / "Sideloadly.exe"
                    if cand.exists():
                        return cand
    except Exception:
        pass
    return None


def download_ipa(url: str, dest_dir: Path) -> Path:
    dest_dir.mkdir(parents=True, exist_ok=True)
    filename = "StudyPilot-unsigned.ipa"
    dest = dest_dir / filename
    print(f"下载 {url}\n  -> {dest}")
    req = urllib.request.Request(url, headers={"User-Agent": "StudyPilot-sideload/1.0"})
    with urllib.request.urlopen(req, timeout=120) as r, open(dest, "wb") as f:
        shutil.copyfileobj(r, f)
    print(f"完成，{dest.stat().st_size / 1024:.0f} KB")
    return dest


def launch_sideloadly(exe: Path, ipa: Path) -> int:
    print(f"启动 Sideloadly：{exe}")
    print(f"  参数：{ipa}")
    # Sideloadly 支持命令行传入 IPA；其余（Apple ID、密码）在界面里填一次并保存。
    proc = subprocess.Popen([str(exe), str(ipa)])
    print("\n在 Sideloadly 窗口里：")
    print("  1. Apple ID 填你的 Apple ID（免费账号即可）")
    print("  2. 勾选“Automatic app refreshing”（自动刷新，防止 7 天过期）")
    print("  3. 点 Start，按提示输入密码和双重认证验证码")
    print("  4. 等进度条到 100% 并出现 Done")
    print(f"\n（已启动 Sideloadly 进程 PID {proc.pid}，窗口关闭后本脚本结束）")
    try:
        return proc.wait()
    except KeyboardInterrupt:
        return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="用 Sideloadly 把未签名 StudyPilot IPA 装到 iPhone")
    ap.add_argument("ipa", nargs="?", help=".ipa 文件路径")
    ap.add_argument("--download", metavar="URL", help="GitHub Actions artifact 下载 URL")
    ap.add_argument("--no-launch", action="store_true", help="只检查文件，不启动 Sideloadly")
    args = ap.parse_args()

    exe = find_sideloadly()
    if not exe:
        print("没有找到 Sideloadly。先运行：winget install iOSGods.Sideloadly", file=sys.stderr)
        return 2

    if args.download:
        ipa = download_ipa(args.download, Path.cwd() / "build")
    elif args.ipa:
        ipa = Path(args.ipa).expanduser().resolve()
    else:
        sys.stdout.write("把 .ipa 路径（或下载 URL）拖到这里后回车：\n> ")
        raw = sys.stdin.readline().strip().strip('"')
        if not raw:
            print("没有输入，退出。", file=sys.stderr)
            return 1
        if raw.lower().startswith("http"):
            ipa = download_ipa(raw, Path.cwd() / "build")
        else:
            ipa = Path(raw).expanduser().resolve()

    if not ipa.is_file():
        print(f"找不到 IPA：{ipa}", file=sys.stderr)
        return 1
    if ipa.suffix.lower() != ".ipa":
        print(f"不是 .ipa 文件：{ipa}", file=sys.stderr)
        return 1

    print(f"IPA：{ipa}  ({ipa.stat().st_size / 1024:.0f} KB)")
    print("提示：安装后 7 天内有效；开着 Sideloadly 自动刷新可续签。")
    if args.no_launch:
        print("--no-launch：仅检查完毕。")
        return 0
    return launch_sideloadly(exe, ipa)


if __name__ == "__main__":
    sys.exit(main())
