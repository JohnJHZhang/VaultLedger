#!/usr/bin/env python3
"""
VaultLedger DMG 构建脚本

不依赖 AppleScript / Finder 自动化权限：
  1. 创建可读写 UDRW 镜像
  2. 挂载并布置内容（App、Applications 链接、隐藏背景图）
  3. 直接生成 .DS_Store 二进制写入窗口/图标/背景布局
  4. 卸载并转换为压缩只读 UDZO
"""
import os
import sys
import shutil
import struct
import subprocess
import plistlib

from ds_store import DSStore
from mac_alias import Alias

VOL_NAME = "VaultLedger"
WINDOW_W, WINDOW_H = 640, 420
ICON_SIZE = 96

APP_SRC = os.path.abspath(sys.argv[1])          # VaultLedger.app 路径
BG_SRC = os.path.abspath(sys.argv[2])           # background.png 路径
OUT_DMG = os.path.abspath(sys.argv[3])          # 输出 dmg 路径
VOL_ICON = os.path.abspath(sys.argv[4]) if len(sys.argv) > 4 else None

WORK = os.path.dirname(OUT_DMG)
RW_DMG = os.path.join(WORK, "VaultLedger-rw.dmg")
MOUNT = "/Volumes/" + VOL_NAME


def seed_empty_dsstore(path):
    """
    ds_store 库的 'w' 模式存在指针未回绕的缺陷，
    这里按官方 Buddy 格式手工写入一个合法的空 .DS_Store 骨架，
    之后用 'r+' 模式正常增删记录。
    """
    if os.path.exists(path) and os.path.getsize(path) >= 2048:
        return
    with open(path, "wb") as f:
        f.write(struct.pack(
            b">I4sIII16s",
            1,
            b"Bud1",
            2048,
            1264,
            2048,
            b"\x00\x00\x10\x0c\x00\x00\x00\x87\x00\x00\x20\x0b\x00\x00\x00\x00",
        ))
        f.write(b"\0" * 2016)

        free_list = [struct.pack(b">5I", 0, 0, 0, 0, 0)]
        for n in range(5, 11):
            free_list.append(struct.pack(b">II", 1, 2 ** n))
        free_list.append(struct.pack(b">I", 0))
        for n in range(12, 31):
            free_list.append(struct.pack(b">II", 1, 2 ** n))
        free_list.append(struct.pack(b">I", 0))

        root = b"".join(
            [struct.pack(b">III", 1, 0, 2048 | 5), struct.pack(b">I", 0) * 255,
             struct.pack(b">I", 0)]
            + free_list
        )
        f.write(root)


def run(cmd, **kw):
    r = subprocess.run(cmd, shell=isinstance(cmd, str), capture_output=True, text=True, **kw)
    if r.returncode != 0:
        sys.stderr.write("CMD FAILED: %s\n%s\n%s\n" % (cmd, r.stdout, r.stderr))
    return r


def clean():
    run(["diskutil", "eject", "force", MOUNT])
    if os.path.exists(RW_DMG):
        os.remove(RW_DMG)


def main():
    if not os.path.isdir(APP_SRC):
        sys.exit("App 不存在: " + APP_SRC)
    if not os.path.isfile(BG_SRC):
        sys.exit("背景图不存在: " + BG_SRC)

    clean()

    # 估算大小：App 体积 + 40MB 余量
    app_size = sum(
        os.path.getsize(os.path.join(dp, f))
        for dp, _, fs in os.walk(APP_SRC) for f in fs
    )
    size_mb = max(60, app_size // (1024 * 1024) + 45)
    print("==> 创建镜像 %d MB" % size_mb)

    r = run(["hdiutil", "create", "-srcfolder", os.path.join(WORK, ".empty_src"),
             "-volname", VOL_NAME, "-fs", "HFS+", "-fsargs", "-c c=64,a=16,e=16",
             "-format", "UDRW", "-size", "%dm" % size_mb, RW_DMG])
    if not os.path.exists(RW_DMG):
        sys.exit("镜像创建失败")

    print("==> 挂载")
    r = run(["hdiutil", "attach", RW_DMG, "-readwrite", "-noverify", "-noautoopen",
             "-mountpoint", MOUNT])
    if not os.path.ismount(MOUNT):
        sys.exit("挂载失败")

    try:
        print("==> 布置内容")
        target_app = os.path.join(MOUNT, "VaultLedger.app")
        if os.path.exists(target_app):
            shutil.rmtree(target_app)
        subprocess.run(["ditto", APP_SRC, target_app], check=True)

        # Applications 符号链接
        link = os.path.join(MOUNT, "Applications")
        if os.path.lexists(link):
            os.remove(link)
        os.symlink("/Applications", link)

        # 隐藏背景图目录
        bg_dir = os.path.join(MOUNT, ".background")
        os.makedirs(bg_dir, exist_ok=True)
        bg_name = os.path.basename(BG_SRC)
        bg_dest = os.path.join(bg_dir, bg_name)
        shutil.copyfile(BG_SRC, bg_dest)

        # 卷图标
        if VOL_ICON and os.path.isfile(VOL_ICON):
            shutil.copyfile(VOL_ICON, os.path.join(MOUNT, ".VolumeIcon.icns"))
            run(["SetFile", "-a", "C", MOUNT])

        print("==> 写入 .DS_Store")
        ds_path = os.path.join(MOUNT, ".DS_Store")
        if os.path.exists(ds_path):
            os.remove(ds_path)

        alias = Alias.for_file(bg_dest)

        icvp = {
            "viewOptionsVersion": 1,
            "iconSize": float(ICON_SIZE),
            "textSize": 12.0,
            "gridSpacing": 100.0,
            "gridOffsetX": 0.0,
            "gridOffsetY": 0.0,
            "labelOnBottom": True,
            "showItemInfo": False,
            "showIconPreview": False,
            "arrangeBy": "none",
            "scrollPositionX": 0.0,
            "scrollPositionY": 0.0,
            "backgroundType": 2,
            "backgroundImageAlias": alias.to_bytes(),
            "backgroundColorRed": 1.0,
            "backgroundColorGreen": 1.0,
            "backgroundColorBlue": 1.0,
        }

        bwsp = {
            "WindowBounds": "{{200, 200}, {%d, %d}}" % (WINDOW_W, WINDOW_H),
            "ShowSidebar": False,
            "ShowStatusBar": False,
            "ShowPathbar": False,
            "ShowTabView": False,
            "ShowToolbar": False,
            "ContainerShowSidebar": False,
            "PreviewPaneVisibility": False,
            "SidebarWidth": 0,
        }

        seed_empty_dsstore(ds_path)

        with DSStore.open(ds_path, "r+") as d:
            d["."]["bwsp"] = bwsp
            d["."]["icvp"] = icvp
            d["VaultLedger.app"]["Iloc"] = (180, 212)
            d["Applications"]["Iloc"] = (460, 212)

        # 让 Finder 忽略 .background 前缀但保留可读
        run(["chflags", "hidden", bg_dir])

        print("==> 卸载")
    finally:
        for _ in range(3):
            r = run(["hdiutil", "detach", MOUNT, "-force"])
            if "error" not in (r.stderr or "").lower() and not os.path.ismount(MOUNT):
                break

    if os.path.ismount(MOUNT):
        sys.exit("卸载失败，请手动处理 " + MOUNT)

    print("==> 转换为压缩只读镜像")
    if os.path.exists(OUT_DMG):
        os.remove(OUT_DMG)
    r = run(["hdiutil", "convert", RW_DMG, "-format", "UDZO", "-imagekey", "zlib-level=9",
             "-o", OUT_DMG])
    if not os.path.exists(OUT_DMG):
        sys.exit("转换失败")

    os.remove(RW_DMG)
    print("==> 完成: " + OUT_DMG)


if __name__ == "__main__":
    os.makedirs(os.path.join(WORK, ".empty_src"), exist_ok=True)
    main()
