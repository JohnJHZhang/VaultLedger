# -*- coding: utf-8 -*-
# dmgbuild 配置：VaultLedger 安装盘布局
import os

APP = defines.get('app_path', 'build/VaultLedger.app')
BG = defines.get('bg_path', 'build/dmgres/background.png')
ICON = defines.get('icon_path', 'Resources/AppIcon.icns')

files = [APP]
symlinks = {'Applications': '/Applications'}

# 卷图标
if os.path.isfile(ICON):
    icon = ICON

# 背景图
if os.path.isfile(BG):
    background = BG

# 窗口尺寸与位置（相对左上角）
window_rect = ((240, 180), (640, 420))

# 图标大小
icon_size = 96
text_size = 12

# 图标位置（坐标系：窗口左上角为原点，y 向下）
icon_locations = {
    'VaultLedger.app': (182, 212),
    'Applications': (458, 212),
}

# 隐藏扩展名、显示为图标视图
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
sidebar_width = 0

default_view = 'icon-view'
include_icon_view_settings = True
arrange_by = None
label_pos = 'bottom'
