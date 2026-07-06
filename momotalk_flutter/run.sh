#!/bin/bash
# 设置 fcitx5 输入法环境变量
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export XMODIFIERS=@im=fcitx

# 运行应用
./build/linux/x64/release/bundle/momotalk