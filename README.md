# gamma

ATTRACTS 向けの対戦ロボット。beta の次世代機。
オムニ 4 輪の車体に、車輪ごとの脚（車高と傾き）と、Yaw / Pitch の 2 軸の首に載せた射出機構を持つ。

![gamma](images/gamma.gif)

## 関連リポジトリ

| 役割 | リポジトリ | 備考 |
|---|---|---|
| 制御基板（砲塔） | [gamma_turret_pcb](https://github.com/rabbits-robotics/gamma_turret_pcb) | [v1.0](https://github.com/rabbits-robotics/gamma_turret_pcb/releases/tag/v1.0)（2026-08-12 発注） |
| 受動分配基板（首） | [gamma_neck_pcb](https://github.com/rabbits-robotics/gamma_neck_pcb) | [v1.0](https://github.com/rabbits-robotics/gamma_neck_pcb/releases/tag/v1.0)（2026-08-13 発注） |
| 受動分配基板（車体） | [gamma_chassis_pcb](https://github.com/rabbits-robotics/gamma_chassis_pcb) | [v1.0](https://github.com/rabbits-robotics/gamma_chassis_pcb/releases/tag/v1.0)（2026-08-10 発注） |
| 制御基板ファームウェア | [gamma_turret_fw](https://github.com/rabbits-robotics/gamma_turret_fw) | ESP32-P4、PlatformIO |
| 共通ライブラリ | [rabcl](https://github.com/rabbits-robotics/rabcl) | ファームと ROS 2 で共用。コミット固定 |
| 共通ライブラリ（ESP32） | [rabcl_esp32](https://github.com/rabbits-robotics/rabcl_esp32) | コミット固定 |
| ROS 2 ワークスペース | [rabbits_ws](https://github.com/rabbits-robotics/rabbits_ws) | Dev Container と取り込み一覧（`default_package_list.repos`） |
| 横断 launch とパッケージ一覧 | [rabbits_bringup](https://github.com/rabbits-robotics/rabbits_bringup) | `gamma.launch.py`（実機）、`gamma_sim.launch.py`（偽ファーム）、`gamma.repos`（コミット固定） |
| 機体固有設定（URDF、脚リンクの寸法） | [rabbits_description](https://github.com/rabbits-robotics/rabbits_description) | `urdf/gamma/`、`config/gamma_linkage.yaml` |
| 操作の割り当て | [rabbits_interface](https://github.com/rabbits-robotics/rabbits_interface) | キーボード・マウスとゲームパッド |
| ファームウェアとの通信 | [rabbits_bridge](https://github.com/rabbits-robotics/rabbits_bridge) | `config/gamma.yaml` |
| 指令と実際の重ね表示（rviz） | [rabbits_gui](https://github.com/rabbits-robotics/rabbits_gui) | |
| 偽ファーム | [rabbits_sim](https://github.com/rabbits-robotics/rabbits_sim) | 実機なしで bridge から先を動かす |
| メカ CAD | 本リポジトリの Releases | CERN-OHL-P-2.0 |

## 環境構築（上位コントローラ側）

Raspberry Pi 5（Ubuntu 24.04 arm64、ROS 2 Jazzy）に入れる。

```bash
# 1. ワークスペース
git clone git@github.com:rabbits-robotics/rabbits_ws.git ~/rabbits_ws
cd ~/rabbits_ws
vcs import src < default_package_list.repos
source /opt/ros/jazzy/setup.bash
colcon build --symlink-install --cmake-args -DCMAKE_BUILD_TYPE=Release

# 2. トランシーバーモジュール用の UART（GPIO14 / 15 を /dev/ttyAMA0 にする。再起動が要る）
echo 'dtparam=uart0=on' | sudo tee -a /boot/firmware/config.txt && sudo reboot

# 3. 自動起動（このリポジトリの pi/ を Pi にコピーして入れる。サービスを動かすユーザーは引数で渡す。省略すると sudo を実行したユーザー）
scp -r pi <ユーザー>@<ホスト>:/tmp/ && ssh <ユーザー>@<ホスト> sudo bash /tmp/pi/install.sh [実行ユーザー]
```

コミット固定版を入れるときは、`default_package_list.repos` の代わりに rabbits_bringup の `gamma.repos` を使う。`gamma.repos` を更新するときは、rabcl を gamma_turret_fw の submodule と同じコミットにする。

`pi/` の中身:

| ファイル | 内容 |
|---|---|
| `gamma_launch.sh` / `gamma_launch.service` | 起動時に `gamma.launch.py` を上げる。入力は既定でゲームモジュール |
| `gamma_record.sh` / `gamma_record.service` | 起動時から rosbag を `~/bags/` に記録する。合計が上限を超えたら古い記録から消す |
| `install.sh` | 上の 4 つを入れて有効にし、起動し直す |

USB-UART 変換のデバイス名（`/dev/serial/by-id/...`）は、使う変換基板に合わせて `gamma_launch.sh` を書き換える。

## システム構成

```
[ Raspberry Pi 5 ]
  ├─ USB-UART 変換（AE-FT234X、3.3V TTL、921600 bps）→ gamma_turret
  └─ GPIO14 / 15（UART、3.3V、115200 bps、受信のみ）← トランシーバーモジュール
  ▼
[ gamma_turret（M5Stack Stamp-P4 / ESP32-P4） ]  ← BNO055 IMU（UART、基板直載せ）
  ├── CAN1（砲塔・ジンバル系）
  │     ├── MHF5005 → 首 Yaw
  │     └── DM3507  → 首 Pitch
  ├── CAN2（車体系。スリップリング経由で gamma_neck → gamma_chassis へ）
  │     ├── DM2325 × 4 → オムニ 4 輪
  │     └── DM4310 × 4 → 脚（各車輪の持ち上げ機構）
  ├── PWM × 2 → ESC → 射出ローラー × 2
  └── UART（半二重） → ST3215 サーボ（装填）
```

## 基板構成

| 基板 | 役割 |
|---|---|
| gamma_turret | 制御基板。Stamp-P4、CAN × 2、ESC の PWM × 2、装填サーボの UART、上位コントローラとの UART、IMU |
| gamma_neck | 受動分配。スリップリングの受け口、首モータへの 24V と CAN1 の分配、CAN2 の通過 |
| gamma_chassis | 受動分配。車輪と脚への 24V と CAN2 の分配 |

マイコンを載せるのは gamma_turret だけ。

### 基板間接続

| 区間 | 内容 |
|---|---|
| gamma_turret ⇔ gamma_neck | 24V 幹線、CAN1（首モータへ）、CAN2（通過） |
| gamma_neck ⇔ gamma_chassis | スリップリング経由。24V、CAN2、ゲームモジュールの線 |
| gamma_chassis → 車輪、脚 | 24V、CAN2 |
| Raspberry Pi 5 ⇔ gamma_turret | USB-UART 変換（AE-FT234X） |
| トランシーバーモジュール → Raspberry Pi 5 | UART を GPIO に直結。モジュールの GND → ピン 6、TX → ピン 10（RXD）、RX → ピン 8（TXD） |

### 電源系統

| 電圧 | 生成元 | 供給先 |
|---|---|---|
| 24V | 幹線（パワーマネジメントモジュールのドライブ電源） | 首モータ、gamma_turret、車体側 |
| 7.4V | 外部 DCDC | ST3215 サーボ、ESC |
| 5V | gamma_turret のレギュレータ（24V から） | Stamp-P4 |
| 5V | モバイルバッテリー | Raspberry Pi 5 |
| 3.3V | Stamp-P4 内蔵 DCDC | BNO055、CAN トランシーバ、上位コントローラとの UART |

### 組立時の注意

- gamma_neck のスリップリング電源入力と MHF5005 の出力は、同じ PH 6P コネクタ。挿し違えると 24V がモータの CAN ピンに入る。シルクを見て確認する
- DAMIAO モータの XT30(2+2) は、太い 2 本が電源、細い 2 本が CAN。付属ケーブルは細い線も赤と黒で、赤が CAN_H、黒が CAN_L
- CAN の終端は、gamma_turret の 120 Ω と、反対側の端にあるモータ内蔵の切替終端で作る。CAN1 は首 Pitch の DM3507、CAN2 は前右の車輪の DM2325 を ON にし、ほかのモータは OFF にする。gamma_neck の終端抵抗は実装しない

## アクチュエータ一覧

| 部位 | モータ | バス |
|---|---|---|
| 首 Yaw | MHF5005（LK） | CAN1 |
| 首 Pitch | DM3507（DAMIAO）。可動角 −15°〜+30° | CAN1 |
| 車輪 | DM2325（DAMIAO）× 4、オムニ | CAN2 |
| 脚 | DM4310（DAMIAO）× 4 | CAN2 |
| 射出 | ESC（Motive-RC XR-7A、BLHeli_S）× 2 | PWM、50 Hz |
| 装填 | ST3215、増速 3:1 | 半二重 UART |

## 共通仕様

| 項目 | 値 |
|---|---|
| 上位コントローラ | Raspberry Pi 5（Ubuntu 24.04、ROS 2 Jazzy） |
| CAN ビットレート | 1 Mbps（2 系統とも） |
| 制御周期 | CAN1 は各関節 1000 Hz、CAN2 は各関節 250 Hz。上位コントローラとの指令とフィードバックは 100 Hz |

## 運用上の注意

- ゲーム中は Pi の Wi-Fi と Bluetooth を切る。競技ルールで、ゲームモジュール以外の無線が禁止されている
- gamma_turret に USB で給電しない。Stamp-P4 の USB-C は書き込みとログ取得にだけ使い、机上で 24V を切るときは USB-C も抜く（理由は設計方針）
- Pi の USB は、5A 電源と認識されない限り合計 600 mA に制限される。過電流保護が働くと全ポートが一斉に落ちる。足りなければ `config.txt` に `usb_max_current_enable=1` を足す
- ゲームパッドで動かすときは、サービスを止めて引数で切り替える（`sudo systemctl stop gamma_launch && gamma_launch.sh gamepad`）。ログは `journalctl -u gamma_launch -f`
- 右後の車輪のモータは、温度の表示が 194 ℃ で固定になっている個体。bag の再生では、このモータの温度のグラフが常に赤になる

## 設計方針

### 競技ルールから決まること

- 寸法は初期 300 × 300 × 300 mm、展開 450 × 450 × 400 mm。バッテリーは合計 100 Wh 以下、弾速は 30 m/s 以下
- 撃破されると、パワーマネジメントモジュールが 24V（ドライブ電源）を切る
- ゲームモジュール以外の無線は使えない

ルールブック本体は運営の配布物なので、このリポジトリには置かない。

### 24V が切れたらマイコンも一緒に落とす

gamma_turret は 24V の幹線から給電し、撃破で 24V が切れるとモータと一緒に落ちる。復電するとファームウェアはコールドスタートする。Raspberry Pi 5 はモバイルバッテリーで動き続ける。

USB でマイコンだけ生かす構成は取らない。USB の 5V が基板の 24V 系へ回り込んで電圧が残り、DAMIAO のモータが低電圧エラーのまま戻らなくなる。

このため、ファームウェアは起動時に待たず、勝手に動き出さない作りにしている。メカは、無通電でもメカストが車体を支える。

### 首は Yaw と Pitch の 2 軸

ロール軸は持たない。脚の可動域との取り合いを避け、首を短くするため。胴体の傾き（リーン）は脚で作る。ソフトでは `roll_joint` を論理関節として残し、ファームウェアは 0 を返す。

### マイコンは 1 枚に集める

制御は gamma_turret に集め、gamma_neck と gamma_chassis は電源と CAN を分配するだけにする。CAN は砲塔側（CAN1）と車体側（CAN2）の 2 系統に分け、車体側だけをスリップリングに通す。

### トランシーバーモジュールは Pi の GPIO に直結する

USB シリアル変換を挟まない。変換基板が短絡すると Pi の USB 全体が落ちるため。モジュールも Pi も 3.3V なので、レベル変換は要らない。

### モータの出力は電流制限の中に収める

機体全体の電流制限は 10 A。首 Yaw のトルク上限と車輪の速度上限（定格の 60 %）は、この中に収まるように決めている。

## 写真

TBD

## 設計メモ

機体全体に関わる設計判断は `docs/` に日付付きで残す。

## ライセンス

このリポジトリの文書は © Rabbits Robotics、[CC BY 4.0](./LICENSE)。
Releases に添付するメカ CAD は CERN-OHL-P-2.0（リリースノートに明記）。
