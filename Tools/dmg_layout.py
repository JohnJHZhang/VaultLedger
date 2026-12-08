#!/usr/bin/env python3
"""
为 VaultLedger.dmg 写入 Finder 视图布局（窗口尺寸、图标位置、背景图）。
不依赖 AppleScript / Finder 自动化权限，直接生成 .DS_Store 二进制。
"""
import sys
import os
from ds_store import DSStore
from ds_store.store import Codec

ds_path = sys.argv[1]          # 挂载点下的 .DS_Store
bg_name = sys.argv[2]          # 背景图文件名（相对 .background 目录）

if os.path.exists(ds_path):
    os.remove(ds_path)

with DSStore.open(ds_path, 'w') as d:
    # 窗口设置：位置、大小、图标视图
    d['.']['bwsp'] = {
        'WindowBounds': '{{200, 200}, {640, 420}}',
        'ShowSidebar': False,
        'ShowStatusBar': False,
        'ShowPathbar': False,
        'ShowTabView': False,
        'ShowToolbar': False,
        'ContainerShowSidebar': False,
        'PreviewPaneVisibility': False,
        'SidebarWidth': 0,
    }
    # 图标视图选项：图标大小、文字大小、排列方式、背景图
    d['.']['icvp'] = {
        'viewOptionsVersion': 1,
        'iconSize': 96.0,
        'textSize': 12.0,
        'gridSpacing': 100.0,
        'gridOffsetX': 0.0,
        'gridOffsetY': 0.0,
        'labelOnBottom': True,
        'showItemInfo': False,
        'showIconPreview': False,
        'arrangeBy': 'none',
        'scrollPositionX': 0.0,
        'scrollPositionY': 0.0,
        'backgroundType': 2,          # 2 = 图片
        'backgroundColorRed': 1.0,
        'backgroundColorGreen': 1.0,
        'backgroundColorBlue': 1.0,
        'backgroundImageAlias': None,
    }
    # 背景图（图片模式）
    d['.']['bgsc'] = {
        'backgroundImageAlias': ('%s/.background/%s' % (os.path.dirname(ds_path), bg_name)),
    }

# 图标位置需分别写入（Iloc 为 16 进制 ASCII 坐标）
with DSStore.open(ds_path, 'w') as d:
    d['VaultLedger.app']['Iloc'] = (180, 212)
    d['Applications']['Iloc'] = (460, 212)

print('DS_Store written:', ds_path)
