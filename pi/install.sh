#!/bin/bash
# Pi 5 に gamma の自動起動を入れる。この pi/ を Pi にコピーして sudo で実行する:
#   scp -r pi <ユーザー>@<ホスト>:/tmp/ && ssh <ユーザー>@<ホスト> sudo bash /tmp/pi/install.sh [実行ユーザー]
# 実行ユーザーは、launch と rosbag 記録を動かすユーザー（~/rabbits_ws を持つユーザー）。
# 引数で渡す。省略すると sudo を実行したユーザーになる。ユニットの @USER@ をこの名前に置き換えて入れる
# やること: launch と rosbag 記録のスクリプトとユニットの設置、beta のサービス（ros2_launch.service）の無効化、
# cloud-init の無効化（apt upgrade 後の再起動で SSH のホスト鍵が作り直されるのを防ぐ）、サービスの有効化と起動（動いていれば起動し直す）
set -e
cd "$(dirname "$0")"
RUN_USER="${1:-${SUDO_USER:-}}"
if [ -z "${RUN_USER}" ] || [ "${RUN_USER}" = "root" ] || ! id "${RUN_USER}" >/dev/null 2>&1; then
  echo "usage: sudo bash install.sh [user]" >&2
  echo "  user: existing non-root user that owns ~/rabbits_ws (default: the user who ran sudo)" >&2
  exit 1
fi
echo "installing gamma services for user ${RUN_USER}"
install -m 755 gamma_launch.sh /usr/local/bin/gamma_launch.sh
install -m 755 gamma_record.sh /usr/local/bin/gamma_record.sh
for unit in gamma_launch.service gamma_record.service; do
  sed "s/@USER@/${RUN_USER}/g" "${unit}" > "/etc/systemd/system/${unit}"
  chmod 644 "/etc/systemd/system/${unit}"
done
systemctl daemon-reload
if systemctl list-unit-files ros2_launch.service >/dev/null 2>&1; then
  systemctl disable --now ros2_launch.service || true  # beta の自動起動。ファイルは残す
fi
touch /etc/cloud/cloud-init.disabled
systemctl enable gamma_launch.service gamma_record.service
# 入れ直しのときも新しいユニットとスクリプトで動くよう、起動し直す（止まっていれば起動する）
systemctl restart gamma_launch.service gamma_record.service
sleep 3
systemctl --no-pager --lines=0 status gamma_launch.service gamma_record.service || true
