#!/bin/bash
# gamma の rosbag を記録する。systemd の gamma_record.service から呼ばれる（/usr/local/bin に置く）。
# 手で動かしてもよい（Ctrl-C で閉じる）。端末無し（systemd）では SIGINT が効かないので、サービスは SIGTERM で止める
# （ros2 bag record は SIGTERM でも bag を閉じる。Docker の sim で確認 2026-11-30）。
#
# - 保存先は ~/bags/<日時>/。mcap、圧縮なし（動作中に圧縮の CPU 負荷を出さない。SSD なので容量で受ける）、500 MB ごとに分割
# - SSD を埋めないように、~/bags の合計が BAGS_MAX_MB（既定 20000 MB）を超えたら古い記録から消す。
#   起動時と、記録中も 5 分ごとに見る（記録中の自分のフォルダは消さない）
# - 目安: 全部で 100 Hz × 5 トピック + 50 Hz × 2 で、およそ 850 MB/h（実測で直す）→ 20 GB で約 24 時間
# - 見るとき: ros2 bag info ~/bags/<日時>、PC に持ってくるなら scp -r
set -e
BAGS_DIR="${HOME}/bags"
BAGS_MAX_MB="${BAGS_MAX_MB:-20000}"
TOPICS=(
  /joint_states /motor_status /motor_commands /reference_command /imu/data
  /game_data_input /game_data_robot /firmware_reboot
)

source /opt/ros/jazzy/setup.bash
source "${HOME}/rabbits_ws/install/setup.bash"
export ROS_DOMAIN_ID=42

OUT="${BAGS_DIR}/$(date +%Y%m%d-%H%M%S)"
mkdir -p "${BAGS_DIR}"

# 合計が上限を超えている間、記録中（$OUT）以外の一番古いフォルダを消す
prune() {
  while [ "$(du -sm "${BAGS_DIR}" | cut -f1)" -gt "${BAGS_MAX_MB}" ]; do
    local oldest
    oldest=$(find "${BAGS_DIR}" -mindepth 1 -maxdepth 1 -type d ! -path "${OUT}" | sort | head -1)
    if [ -z "${oldest}" ]; then
      echo "bags over ${BAGS_MAX_MB} MB but only the current recording remains" >&2
      return 0
    fi
    echo "removing old bag ${oldest}"
    rm -rf "${oldest}"
  done
}

prune
( while sleep 300; do prune; done ) &
PRUNER=$!
trap 'kill ${PRUNER} 2>/dev/null' EXIT

ros2 bag record -o "${OUT}" -s mcap \
  --max-bag-size 500000000 \
  --topics "${TOPICS[@]}"
