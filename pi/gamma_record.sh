#!/bin/bash
# gamma の rosbag を記録する。systemd の gamma_record.service から呼ばれる（/usr/local/bin に置く）。
# 手で動かしてもよい（Ctrl-C で閉じる）。端末無し（systemd）では SIGINT が効かないので、サービスは SIGTERM で止める
# （ros2 bag record は SIGTERM でも bag を閉じる。Docker の sim で確認）。
#
# - 保存先は ~/bags/<日時>/。mcap、圧縮なし（動作中に圧縮の CPU 負荷を出さない。SSD なので容量で受ける）、500 MB ごとに分割
# - SSD を埋めないように、~/bags の合計が BAGS_MAX_MB（既定 20000 MB）を超えたら古い記録から消す。
#   起動時と、記録中も 5 分ごとに見る（記録中の自分のフォルダは消さない）
# - 目安: 実測で約 700 MB/h（129 MB / 11 分）→ 20 GB で約 28 時間
# - 見るとき: ros2 bag info ~/bags/<日時>、PC に持ってくるなら scp -r
# - 起動直後は、時計が NTP で合う前（実測で起動から 45〜76 s）なので、待たずに古い時計のまま記録を始める。
#   記録中に時計が CLOCK_JUMP_MS（既定 2000 ms）以上飛んだら、その bag を閉じて、新しい時刻のフォルダで記録し直す
#   （切り替えに約 1 s かかり、その間は記録が欠ける。飛びは POLL_S ごとに見るので、閉じる bag の最後の
#   0.2〜0.3 s には、飛んだあとの時刻のメッセージが混ざる）。
#   ネットワークが無いとき（試合中）は時計が合わないので、最初のフォルダのまま記録が続く
set -e
BAGS_DIR="${HOME}/bags"
BAGS_MAX_MB="${BAGS_MAX_MB:-20000}"
CLOCK_JUMP_MS="${CLOCK_JUMP_MS:-2000}"
PRUNE_PERIOD_S=300
POLL_S=0.2  # 時計の飛びと、記録の生死を見る間隔
TOPICS=(
  /joint_states /motor_status /motor_commands /reference_command /imu/data
  /game_data_input /game_data_robot /firmware_reboot
)

source /opt/ros/jazzy/setup.bash
source "${HOME}/rabbits_ws/install/setup.bash"
export ROS_DOMAIN_ID=42

OUT=""
REC=""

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

# 壁時計と、起動からの経過時間の差 [ms]。時計が合わせ直されると、この差が飛ぶ
clock_offset_ms() {
  local up
  read -r up _ < /proc/uptime  # 例: 12345.67
  echo $(( $(date +%s%3N) - 10#${up/./} * 10 ))
}

start_record() {
  OUT="${BAGS_DIR}/$(date +%Y%m%d-%H%M%S)"
  local n=1
  while [ -e "${OUT}" ]; do  # 時計が戻って同じ名前になったとき
    n=$((n + 1))
    OUT="${BAGS_DIR}/$(date +%Y%m%d-%H%M%S)-${n}"
  done
  CLOCK_BASE_MS=$(clock_offset_ms)
  ros2 bag record -o "${OUT}" -s mcap \
    --max-bag-size 500000000 \
    --topics "${TOPICS[@]}" &
  REC=$!
}

stop_record() {
  if [ -n "${REC}" ]; then
    kill -TERM "${REC}" 2>/dev/null || true
    wait "${REC}" 2>/dev/null || true
    REC=""
  fi
}

trap 'stop_record; exit 0' TERM INT

mkdir -p "${BAGS_DIR}"
prune
start_record
polls=0
prune_polls=$(awk "BEGIN { print int(${PRUNE_PERIOD_S} / ${POLL_S}) }")
while true; do
  sleep "${POLL_S}" &
  wait $! || true
  if ! kill -0 "${REC}" 2>/dev/null; then
    # 記録が自分で終わった（異常）。0 以外で抜けて、サービスの再起動に任せる
    wait "${REC}" 2>/dev/null || true
    echo "ros2 bag record exited" >&2
    exit 1
  fi
  jump=$(( $(clock_offset_ms) - CLOCK_BASE_MS ))
  if [ "${jump#-}" -ge "${CLOCK_JUMP_MS}" ]; then
    echo "clock jumped by ${jump} ms, closing ${OUT} and recording to a new folder"
    stop_record
    start_record
  fi
  polls=$((polls + 1))
  if [ "${polls}" -ge "${prune_polls}" ]; then
    polls=0
    prune
  fi
done
