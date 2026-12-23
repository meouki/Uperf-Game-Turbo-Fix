#!/system/bin/sh
#
# Copyright (C) 2021-2022 Matt Yang
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

BASEDIR="$(dirname $(readlink -f "$0"))"
. $BASEDIR/pathinfo.sh
. $BASEDIR/libsysinfo.sh

# $1:error_message
abort() {
    echo "$1"
    echo "! Uperf Game Turbo installation failed."
    exit 1
}

# $1:file_node $2:owner $3:group $4:permission $5:secontext
set_perm() {
    chown $2:$3 $1
    chmod $4 $1
    chcon $5 $1
}

# $1:directory $2:owner $3:group $4:dir_permission $5:file_permission $6:secontext
set_perm_recursive() {
    find $1 -type d 2>/dev/null | while read dir; do
        set_perm $dir $2 $3 $4 $6
    done
    find $1 -type f -o -type l 2>/dev/null | while read file; do
        set_perm $file $2 $3 $5 $6
    done
}

install_uperf() {
    echo "- Finding platform specified config"
    echo "- ro.board.platform=$(getprop ro.board.platform)"
    echo "- ro.product.board=$(getprop ro.product.board)"

    local target
    local cfgname
    target="$(getprop ro.board.platform)"
    cfgname="$(get_config_name $target)"
    if [ "$cfgname" == "unsupported" ]; then
        target="$(getprop ro.product.board)"
        cfgname="$(get_config_name $target)"
    fi

    if [ "$cfgname" == "unsupported" ] || [ ! -f $MODULE_PATH/config/$cfgname.json ]; then
        abort "! Target [$target] not supported."
    fi

    echo "- Uperf config is located at $USER_PATH"
    mkdir -p $USER_PATH
    mv -f $USER_PATH/uperf.json $USER_PATH/uperf.json.bak
    cp -f $MODULE_PATH/config/$cfgname.json $USER_PATH/uperf.json
    [ ! -e "$USER_PATH/perapp_powermode.txt" ] && cp $MODULE_PATH/config/perapp_powermode.txt $USER_PATH/perapp_powermode.txt
    if [ ! -f "$USER_PATH/cur_powermode.txt" ] || [ "$(cat "$USER_PATH/cur_powermode.txt" 2>/dev/null)" != "balance" ]; then
        echo "balance" >"$USER_PATH/cur_powermode.txt"
    fi
    rm -f "$FLAG_PATH/init_balance_done"
    rm -rf $MODULE_PATH/config
    set_perm_recursive $BIN_PATH 0 0 0755 0755 u:object_r:system_file:s0
}

fix_module_prop() {
    mkdir -p /data/adb/modules/uperf/
    cp -f "$MODULE_PATH/module.prop" /data/adb/modules/uperf/module.prop
}

unlock_limit(){
if [[ ! -d $MODPATH/system/vendor/etc/perf/ ]];then
  dir=$MODPATH/system/vendor/etc/perf/
  mkdir -p $dir
fi

for i in ` ls /system/vendor/etc/perf/ `
do
  touch $dir/$i 
done
}

echo ""
echo "* Uperf URL: https://github.com/yc9559/uperf/"
echo "* Uperf Game Turbo URL: https://github.com/yinwanxi/Uperf-Game-Turbo"
echo "* Author: Matt Yang ❤️吟惋兮❤️改"
echo "* Version: Game Turbo 1.35-fix based on uperf904"
echo "* 请不要破坏Uperf运行环境"
echo "* "
echo "* 极速模式请自备散热，删除温控体验更佳"
echo "* 本模块与限频模块、部分优化模块冲突"
echo "* 模块可能与第三方内核冲突"
echo "* 请自行事先询问内核作者"
echo "* 请不要破坏Uperf Game Turbo运行环境!!!"
echo "* 请不要自行更改/切换CPU调速器!!!"
echo "* "
echo "* ❤️吟惋兮❤️"
echo "- 正在为您安装Uperf Game Turbo❤️"
echo "-----------------------------------------------------"
echo "-----------------------------------------------------"
echo "* Uperf URL: https://github.com/yc9559/uperf/"
echo "* Uperf Game Turbo URL: https://github.com/yinwanxi/Uperf-Game-Turbo"
echo "* Author: Matt Yang ❤️yinwanxi❤️改"
echo "* Version: Game Turbo 1.35-fix based on uperf904"
echo "* Please do not destroy the Uperf running environment"
echo "* Please prepare for heat dissipation at fast mode"
echo "* It is better to delete termal"
echo "* This module conflicts with the frequency limiting module and some optimization modules"
echo "* Module may conflict with some kernel"
echo "* Please ask the kernel author in advance"
echo "* Please do not destroy the Uperf Game Turbo running environment!!!"
echo "* Please do not change/switch the CPU controller yourself!!!"
echo "* "
echo "* ❤ yinwanxi❤️"
echo "- Installing Uperf Game Turbo for you❤️"

install_uperf
#unlock_limit
echo "* Uperf Game Turbo安装成功❤️"
echo "* Uperf Game Turbo installed successfully❤️"
echo "* 模块安装完成❤️"
echo "* 重启即可"
echo "* 欢迎使用Uperf Game Turbo"
echo "* 祝体验愉快"
echo "* Module installation completed❤️"
echo "* Please reboot"
echo "* Welcome to Uperf Game Turbo"
echo "* Have a pleasant experience"
fix_module_prop