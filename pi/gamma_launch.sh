#!/bin/bash
# gamma の自動起動スクリプト。systemd の gamma_launch.service から呼ばれる（/usr/local/bin に置く）。
# 手で試すときもこれをそのまま実行すればよい。ログは journalctl -u gamma_launch -f
#
# 入力は既定でゲームモジュール（input:=game_client、トランシーバーは GPIO の /dev/ttyAMA0）。
# ゲームパッドで動かすときはサービスを止めて引数で切り替える:
#   sudo systemctl stop gamma_launch && gamma_launch.sh gamepad
set -e
INPUT="${1:-game_client}"
# 走りの速度（歩きはその 0.4 倍）。fw の上限は 1.0 m/s / 3.0 rad/s。接地初日（2026-12-01）は 0.2 / 0.5。2026-12-02 に 0.6 / 1.0（車輪 11.3 / 4.4 rad/s）。無限回転（SPIN 4.0）と重なると fw の WHEEL_VEL_MAX 24 で並進が 0.34 m/s（手動旋回も重ねると 0.11）まで縮む
MAX_OMNI_VEL="${MAX_OMNI_VEL:-0.6}"
MAX_OMNI_ROT_VEL="${MAX_OMNI_ROT_VEL:-1.0}"
source /opt/ros/jazzy/setup.bash
source "${HOME}/rabbits_ws/install/setup.bash"
export ROS_DOMAIN_ID=42
exec ros2 launch rabbits_bringup gamma.launch.py \
  device:=/dev/serial/by-id/usb-FTDI_FT230X_Basic_UART_DP04TJ8I-if00-port0 \
  game_device:=/dev/ttyAMA0 \
  "input:=${INPUT}" gamepad:=onefun_ps4_native rviz:=false \
  "max_omni_vel:=${MAX_OMNI_VEL}" "max_omni_rot_vel:=${MAX_OMNI_ROT_VEL}"
