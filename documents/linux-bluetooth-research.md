# Linux 桌面蓝牙兼容性调研

## 结论

- 本地控制器枚举、远端设备发现、蓝牙配对、服务可用和厂商账号绑定各有独立的验证点。Linux 主机侧已有开源内核驱动、BlueZ 和桌面客户端。部分控制器依赖可再分发的厂商二进制固件，版本和许可按实际文件核对。[Linux 蓝牙驱动配置](https://github.com/torvalds/linux/blob/v6.18/drivers/bluetooth/Kconfig)
  · [BlueZ Device1](https://github.com/bluez/bluez/blob/5.87/doc/org.bluez.Device.rst) ·
  [linux-firmware WHENCE](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/main/WHENCE)
- 只显示 MAC 地址时，先检查 BlueZ `Name` 和
  `Alias`。设备名在经典蓝牙 EIR、BLE 广播或扫描响应中均可省略。BlueZ
  5.87 在没有用户别名和已知名称时把地址用作
  `Alias`。随机地址也可能出现在正常工作设备上。[Bluetooth SIG 数据类型规范](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/CSS_v12/out/en/supplement-to-the-bluetooth-core-specification/data-types-specification.html)
  · [BlueZ 回退实现](https://github.com/bluez/bluez/blob/5.87/src/device.c#L1019-L1058)
- 按精确词检索和腾讯一手资料，“连连蓝牙”最可能指腾讯连连 IoT。具体设备型号尚未提供。纯 BLE 设备接入（LLSync）、BLE 辅助 Wi-Fi 配网和 ESP32
  BluFi 要分别验证。可用 BlueZ 或 Bleak 开发 Linux 主机端。已查到腾讯的移动端参考源码、嵌入式设备端样例及社区 BluFi 主机实现。按
  `LLSync`、`LLSync Linux`、`LLSync gateway` 和 `LLSync BlueZ`
  检索 GitHub 仓库及代码后，未查到可直接安装且覆盖腾讯连连发现、绑定、控制及重连的通用 Linux 客户端。[腾讯连连产品页](https://cloud.tencent.com/product/iot-class)
  · [腾讯纯 BLE 接入指南][llsync-guide] ·
  [腾讯小程序示例](https://github.com/tencentyun/qcloud-iotexplorer-appdev-miniprogram-sdk-demo/blob/6d6c8b70977e8c5103e1ec4d0ba5f242051936ab/demo/miniprogram/pages/add-device/llsync/llsync.js)
  · [Bleak Linux 后端](https://bleak.readthedocs.io/en/latest/backends/linux.html)

## 按症状定位

| 现象                                         | 可能原因                                                                                                                                                                                         | 优先区分方法                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| -------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `bluetoothctl list` 没有控制器               | USB／PCIe／UART 枚举、硬件开关、驱动绑定或初始化失败、固件缺失、蓝牙服务未运行                                                                                                                   | 对照 `lsusb -t`、`lspci -nnk`、`rfkill`、sysfs 的 `hciX` 和内核日志。已有 `hciX` 时仍查固件加载和 `bluetoothd`。 [内核 rfkill](https://docs.kernel.org/driver-api/rfkill.html) · [HCI 设备注册](https://github.com/torvalds/linux/blob/v6.18/net/bluetooth/hci_core.c#L2580-L2680)                                                                                                                                                                                                                                                                                                                                      |
| 其他设备可见，目标设备始终找不到             | 外设未进入配对或配网窗口、仍连接另一台主机、电量不足或休眠、选错 BR/EDR 或 LE、接收质量低、桌面过滤、外设在专用接收器模式。某些厂商 App 还会显示其广告中识别出来的产品，桌面列表可能筛掉这种广播 | 让同一目标明确进入正确模式，暂停其他主机自动回连，近距离分别跑 `scan le` 和 `scan bredr`。用 `btmon` 看 HCI 收到的是 LE 广告还是经典 Inquiry Result。HCI 有结果、D-Bus 无设备时查 BlueZ 的发现条件和过滤。D-Bus 有设备、界面无记录时查面板的显示规则。 [BlueZ Adapter1](https://github.com/bluez/bluez/blob/5.87/doc/org.bluez.Adapter.rst) · [BlueZ CLI](https://github.com/bluez/bluez/blob/5.87/doc/bluetoothctl.rst)                                                                                                                                                                                                |
| 目标只显示地址，或看似反复出现新地址         | LE 广告未含 Local Name、名称位于扫描响应、经典蓝牙名称请求超时、私有随机地址轮换、桌面使用了地址别名                                                                                             | 比较同一窗口的 HCI Local Name、扫描响应或经典 Remote Name 事件，以及 D-Bus `Name`、`Alias`、`AddressType`。已确认身份的自有设备才适合设别名。`random` 只说明地址类型，是否为可解析私有地址及是否轮换需进一步确认。 [Bluetooth SIG Local Name](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/CSS_v12/out/en/supplement-to-the-bluetooth-core-specification/data-types-specification.html) · [BlueZ Device1](https://github.com/bluez/bluez/blob/5.87/doc/org.bluez.Device.rst)                                                                                                                   |
| 配对失败或配对后立刻掉线                     | Agent 未注册、配对确认超时、两端缓存的密钥不匹配、双系统重新配对覆盖外设端密钥、外设被另一主机抢连、设备的应用层鉴权未完成                                                                       | 区分 BlueZ `Paired`、`Bonded`、`Connected`、`ServicesResolved` 和厂商 App 登录或绑定。仅在有密钥错误或外设已清除记录等依据时，清理该目标在两端的记录并重新配对。`bluetoothctl pair` 对已经配对的目标会先移除现有配对。 [BlueZ Device1](https://github.com/bluez/bluez/blob/5.87/doc/org.bluez.Device.rst) · [BlueZ CLI](https://github.com/bluez/bluez/blob/5.87/doc/bluetoothctl.rst#pair)                                                                                                                                                                                                                             |
| 多个设备一起断，或整机唤醒/闲置后才断        | 本地控制器重置、USB 电源管理、系统挂起恢复、厂商固件或内核回归                                                                                                                                   | 同时间对齐 `btmon`、内核与 BlueZ 日志，查控制器下线、USB reset、固件重载、HCI command timeout，再分开复现运行时空闲与整机休眠。 [USB 电源管理](https://www.kernel.org/doc/html/v6.18/driver-api/usb/power-management.html) · [btusb 挂起处理](https://github.com/torvalds/linux/blob/v6.18/drivers/bluetooth/btusb.c#L4408-L4470)                                                                                                                                                                                                                                                                                       |
| 只有声音卡顿、麦克风一开就变差，或输入无事件 | 无线干扰、音频从 A2DP 转 HFP/HSP、编解码器协商、WirePlumber 会话策略、LE Audio 的 ISO／BAP 支持，或 HID/HOGP 输入路径                                                                            | 查 HCI 是否实际断链、BlueZ `Connected` 是否变化、`wpctl status -n` 的音频节点和 profile 是否切换。输入设备还要查系统输入事件。蓝牙版本号只能提供线索，LE Audio 要确认双方角色、控制器 ISO 能力及各软件层支持。 [WirePlumber 0.5 Bluetooth](https://pipewire.pages.freedesktop.org/wireplumber/daemon/configuration/bluetooth.html) · [Bluetooth SIG HCI 功能规范](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core-60/out/en/host-controller-interface/host-controller-interface-functional-specification.html) · [BlueZ input 实现](https://github.com/bluez/bluez/tree/5.87/profiles/input) |

`btmon` 的 HCI `Disconnection Complete` reason 可缩小范围。`0x08`
是链路超时，可能涉及距离、干扰、外设停机或控制器异常。`0x13`、`0x15`、`0x16`
分别指远端终止、远端报告关机、本机终止。`0x05`、`0x06` 把排查指向认证失败或缺少密钥。建立连接阶段的
`0x3E` 是建立失败或同步超时。将 reason 与事件类型、连接句柄、时间和日志一起判读。BlueZ D-Bus 另提供
`Timeout`、`Remote`、`Local`、`Authentication`、`Suspend`
等粗粒度事件。[Bluetooth SIG 控制器错误码](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Core-60/out/en/architecture,-change-history,-and-conventions/controller-error-codes.html)
· [BlueZ Disconnected 信号](https://github.com/bluez/bluez/blob/5.87/doc/org.bluez.Device.rst)

2.4 GHz Wi-Fi、蓝牙和近处 USB
3.x 设备都可能影响接收条件。用同一外设、距离和负载做单变量对照，分别比较 2.4 GHz 与 5/6 GHz
Wi-Fi、USB 控制器靠近或远离高速外设和线缆、同机另一已知可用适配器。Realtek `rtw89`
的上游修复曾通过 Wi-Fi 扫描时隙调度减少 A2DP 中断，也修过唤醒后的蓝牙重连问题。共存缺陷的补丁有时在 Wi-Fi 驱动。[Intel USB 3.0 干扰白皮书](https://www.usb.org/sites/default/files/327216.pdf)
·
[rtw89 A2DP 共存修复](https://github.com/torvalds/linux/commit/ebea22c7f1b2f06f4ff0719d76bd19830cf25c9f)
·
[rtw89 唤醒后重连修复](https://github.com/torvalds/linux/commit/3ba79eaee051373234c7e75153a29509fff37ccb)

## 主机驱动与固件

驱动示例以 Linux 上游 `v6.18` 为基线。兼容性核对至少需要**总线、USB VID:PID 或 PCI
ID、硬件修订、实际绑定驱动、运行内核与固件版本**。USB Bluetooth HCI 可按通用接口类 `e0/01/01` 匹配
`btusb`，厂商初始化和 quirks 还有自己的匹配路径。组合网卡的蓝牙功能可能通过独立 USB 或 UART 枚举，Wi-Fi 可用只验证了 Wi-Fi 那条路径。USB
VID:PID 也可能被不同芯片复用，例如 `0a12:0001`
有按控制器 HCI 修订识别的兼容逻辑。[btusb 匹配表](https://github.com/torvalds/linux/blob/v6.18/drivers/bluetooth/btusb.c#L60-L185)
· [CSR 识别逻辑](https://github.com/torvalds/linux/blob/v6.18/drivers/bluetooth/btusb.c#L2415-L2520)
· [上游模块映射](https://github.com/torvalds/linux/blob/v6.18/drivers/bluetooth/Makefile)

| 硬件或接口          | 开源驱动路径                                                         | 核对重点                                                                                                                                                                                                                                                                                                                                                                                            |
| ------------------- | -------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Intel               | USB `btusb` → `btintel`。部分 Intel 控制器有 `btintel_pcie`          | 由控制器版本决定 `intel/` 下的 `.sfi`、`.ddc` 或旧式 `.bseq`。PCIe 路径查对应 PCI ID。 [Intel 初始化](https://github.com/torvalds/linux/blob/v6.18/drivers/bluetooth/btintel.c) · [PCIe 匹配表](https://github.com/torvalds/linux/blob/v6.18/drivers/bluetooth/btintel_pcie.c#L24-L48)                                                                                                              |
| Realtek             | `btusb` → `btrtl`。部分 UART 模组用 `hci_uart` 的 H5                 | USB `0bda:8771` 有 Realtek 匹配。8761BU USB 分支查 `rtl_bt/rtl8761bu_*`，8761B UART 分支查 `rtl8761b_*`。配置文件是否必需由芯片条目决定。 [USB 匹配](https://github.com/torvalds/linux/blob/v6.18/drivers/bluetooth/btusb.c#L765-L794) · [芯片与固件匹配](https://github.com/torvalds/linux/blob/v6.18/drivers/bluetooth/btrtl.c#L200-L242)                                                         |
| MediaTek            | `btusb` → `btmtk`，另有 `btmtkuart`                                  | MT7922、MT7925 等按控制器 ID、固件版本及 flavor 构造路径。上游曾单独新增 `13d3:3633` 的 MT7922 匹配。 [设备 ID 补丁](https://github.com/torvalds/linux/commit/70cd38d22d4659ca8133c7124528c90678215dda) · [MediaTek 固件加载](https://github.com/torvalds/linux/blob/v6.18/drivers/bluetooth/btmtk.c)                                                                                               |
| Broadcom／Cypress   | USB `btusb` → `btbcm`，部分 UART 用 `hci_bcm`                        | 查控制器修订、USB ID 和板名相关的 `brcm/*.hcd`。部分 PatchRAM 路径在耗尽候选后仍返回成功，须结合日志判断固件补丁是否加载。 [PatchRAM 查找](https://github.com/torvalds/linux/blob/v6.18/drivers/bluetooth/btbcm.c#L610-L710) · [UART 设备树绑定](https://github.com/torvalds/linux/blob/v6.18/Documentation/devicetree/bindings/net/bluetooth/brcm,bluetooth.yaml)                                  |
| Qualcomm／Atheros   | USB `btusb` 对应厂商分支，部分老款用 `ath3k`，部分 UART 用 `hci_qca` | 按总线、芯片与板级变体查补丁、NVM 和韧体。上游曾修复无板号 WCN6855 GF 变体的 NVM 选择。 [蓝牙模块映射](https://github.com/torvalds/linux/blob/v6.18/drivers/bluetooth/Makefile) · [WCN6855 NVM 修复](https://github.com/torvalds/linux/commit/43015955795a619f7ca4ae69b9c0ffc994c82818)                                                                                                             |
| 专用 USB 无线接收器 | USB HID 或厂商专用协议，例如 Logitech Unifying 的 `hid-logitech-dj`  | 该模式下用系统 HID 和明确支持该接收器的工具。Solaar 能管理许多 Logitech 接收器和受支持设备的扩展功能。仅在适配器支持切换为 HCI 设备时适用 `hid2hci`。 [内核 HID 匹配](https://github.com/torvalds/linux/blob/v6.18/drivers/hid/hid-logitech-dj.c#L1934-L1962) · [Solaar](https://github.com/pwr-Solaar/Solaar) · [BlueZ hid2hci 规则](https://github.com/bluez/bluez/blob/5.87/tools/hid2hci.rules) |

日志出现 `Direct firmware load ... failed`
时，记录驱动请求的**确切文件名**，核对之后是否有替代文件成功加载。通过发行版更新或补齐正确固件，保留可启动的旧内核和固件组合做复测。新硬件先查匹配表、Kconfig 和相应 stable 回移补丁，避免用 USB 动态 ID 强行绑定后缺失该型号的必要初始化。若是确定的驱动回归，提交首个已知故障版本、最后可用版本、设备修订和可复现日志。[内核固件查找路径](https://docs.kernel.org/driver-api/firmware/fw_search_path.html)
· [linux-firmware WHENCE](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/main/WHENCE) ·
[Linux stable 回移规则](https://docs.kernel.org/process/stable-kernel-rules.html)

## 腾讯连连的 Linux 适配

腾讯将连连定义为覆盖 IoT
Explorer、官方微信小程序及配套 SDK 的品牌。开发者应先取得设备铭牌型号、固件版本、官方配网方式和产品数据模板，再识别当前广播属于纯 BLE 绑定、临时 Wi-Fi 配网还是另一种模式。腾讯的 LLSync 接入指南和 ESP32 示例分别显示不同的 GATT 服务、广播内容及 MTU 行为，版本和产品模式应以厂商资料与目标设备实测为准。[腾讯连连产品页](https://cloud.tencent.com/product/iot-class)
·
[腾讯云 SDK 接入指引存档](https://web.archive.org/web/20240510004042/https://cloud.tencent.com/document/product/1081/48398)
· [腾讯纯 BLE 接入指南][llsync-guide] ·
[ESP32 连连配网示例](https://github.com/xuhongv/qcloud-esp32-llsync-mqtt)

| 实际需求                              | 开源路径                                                                                                      | 当前证据与条件                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| ------------------------------------- | ------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 确认设备是否在广播、能否建立 BLE 链路 | `btmon`、`bluetoothctl`、BlueZ D-Bus 或 Bleak                                                                 | 用新鲜广播的 `AddressType`、RSSI、`ManufacturerData`、`ServiceData` 和设备进入配网模式的时间交叉识别。腾讯纯 BLE 指南举例使用 Manufacturer Specific Data 和 `0xFEE7`，并给出完整私有服务 UUID `0000ffe0-65d0-4e20-b56a-e493541ba4e2`。厂商标识可用于缩小范围，产品身份用实际广播结构与 GATT 确认。 [腾讯指南 §3.5、§4][llsync-guide] · [Bleak 扫描接口](https://bleak.readthedocs.io/en/latest/api/scanner.html)                                                                                                                                                                                        |
| 纯 BLE LLSync 绑定、控制、状态订阅    | 用 BlueZ `GattCharacteristic1` 或 Bleak 承载协议，按腾讯 iOS 指南和小程序绑定流程实现 Linux central           | 通信层需识别特征、订阅通知、按实际 ATT MTU 分片，以及实现 TLV 和产品数据模板。应用层有绑定确认、设备签名、授权接口和重连鉴权。`Connected=true`、`ServicesResolved=true` 后仍需验证这些步骤。优先让官方 App 在同型号设备走通，确认目标账号或开发者项目的权限。 [腾讯 iOS 指南][llsync-guide] · [小程序 bindDevice 示例](https://github.com/tencentyun/qcloud-iotexplorer-appdev-miniprogram-sdk-demo/blob/6d6c8b70977e8c5103e1ec4d0ba5f242051936ab/demo/miniprogram/pages/add-device/llsync/llsync.js) · [BlueZ GATT API](https://github.com/bluez/bluez/blob/5.87/doc/org.bluez.GattCharacteristic.rst) |
| 让 Wi-Fi＋BLE 设备入网                | 优先用该型号说明书对应的腾讯连连 App、小程序或官方网关完成配网。若需开发 Linux 配网工具，按设备确认的协议实现 | 腾讯 LLSync Wi-Fi 配网示例是在 ESP32 外设上运行的固件，展示 BLE 传输、Wi-Fi 上线及 MQTT 绑定。确认目标固件运行的是 Espressif BluFi 时，可评估 MIT `pyBlufi`（项目自述 WIP）或 GPLv3 `BluFiPy`，逐项验证 GATT、分片和安全协商。腾讯产品若另外要求平台绑定 token，仍要走授权流程。 [ESP32 连连示例](https://github.com/xuhongv/qcloud-esp32-llsync-mqtt) · [Espressif BluFi](https://docs.espressif.com/projects/esp-idf/en/stable/esp32/api-guides/ble/blufi.html) · [pyBlufi](https://github.com/nagver/pyBlufi) · [BluFiPy](https://github.com/eroto/BluFiPy)                                          |
| 在 Linux 上管理已入网设备             | 有平台控制权限时评估腾讯 IoT Explorer 应用端 API，或按具体型号使用官方网关的公开接口                          | API 权限、设备归属、数据模板及项目是否可用需以实际项目为准。官方 Android App/SDK 仓库可参考应用流程，MIT `qcloud-iotexplorer-bluetooth-adapter` 的底层接口调用微信 `wx.*`，可复用设计或算法，Linux 端需提供 BlueZ 后端。 [腾讯 Android App/SDK](https://github.com/tencentyun/iot-link-android) · [小程序适配器及许可证](https://github.com/tencentyun/qcloud-iotexplorer-bluetooth-adapter) · [微信原生 BLE 调用](https://github.com/tencentyun/qcloud-iotexplorer-bluetooth-adapter/blob/master/src/core/nativeBluetoothApi.ts)                                                                       |

腾讯原嵌入式 SDK 的 GitHub 地址在本次查阅时返回 404。公开资料仍有 Apache-2.0 的 RT-Thread/nRF5x/NimBLE 移植和杰理 AC63 接入文档，可用于理解外设端 GATT
Server、状态机和示例设备行为。Linux 主机端承担 central 角色，对应手机或网关一侧。[原腾讯设备端 SDK](https://github.com/tencentyun/qcloud-iot-explorer-BLE-sdk-embedded)
· [LLSync_sdk_adapter](https://github.com/supperthomas/LLSync_sdk_adapter) ·
[杰理 AC63 接入文档](https://doc.zh-jieli.com/SDKWiki/master/Jieli-Tech/fw-AC63_BT_SDK/9-third-party-integrations/9.5-tencent-ll.html)

对 Linux 主机程序，最小验收顺序为：确认指定型号在规定模式能发现 → 建链并枚举预期 GATT 与权限 → 官方账号下完成授权的绑定 → 读取或订阅一个已知属性 → 通过一个可回退的控制验证数据模板 → 外设断电、主机休眠或扫描地址变化后重新发现并鉴权。对 Wi-Fi 配网另核对设备加入 AP、获取地址和平台绑定各自的结果。只需使用现成产品时，移动 App／小程序或网关的成本较低。需要把指定设备纳入 Linux 自动化时，优先实现对应型号的用户态客户端。HCI 枚举、命令、收包或恢复的可复现异常可作为调查驱动与固件的依据。
[腾讯 iOS 指南 §5][llsync-guide] ·
[BlueZ Device1](https://github.com/bluez/bluez/blob/5.87/doc/org.bluez.Device.rst)

其他产品的附近弹窗和扩展功能也有类似分层。Google Fast Pair、Microsoft Swift
Pair 各自定义用于快速识别的 BLE 广告和配对流程。支持正常配对模式的耳机、键鼠可以先验证标准 A2DP、HFP、HID/HOGP。LibrePods 则展示了在特定 AirPods 型号上，用 Linux 用户态补充电量、降噪和佩戴检测的路径。Blueman 和 Noctalia 都通过 BlueZ 工作，适合互相对照界面表现。[Google Fast Pair](https://developers.google.com/nearby/fast-pair/specifications/introduction)
·
[Microsoft Swift Pair](https://learn.microsoft.com/en-us/windows-hardware/design/component-guidelines/bluetooth-swift-pair)
· [LibrePods 功能矩阵](https://github.com/librepods-org/librepods#feature-availability) ·
[Blueman](https://github.com/blueman-project/blueman) ·
[Noctalia v5](./noctalia-v5.md#蓝牙扫描列表仅显示地址)

## 可复现的最短排查流程

**1. 定位控制器和版本。** `hci0` 需替换成现场控制器。有多个控制器时，先用 `bluetoothctl list` 再
`select <控制器地址>`。USB 还可用 `lsusb -v -d VID:PID` 补记 `bcdDevice`
和接口描述符。[BlueZ CLI](https://github.com/bluez/bluez/blob/5.87/doc/bluetoothctl.rst) ·
[USB 驱动 probe](https://github.com/torvalds/linux/blob/v6.18/drivers/bluetooth/btusb.c#L3968-L4030)

```bash
uname -r
bluetoothctl --version
bluetoothctl list
bluetoothctl show
rfkill list bluetooth
lsusb
lsusb -t
lspci -nnk
readlink -f /sys/class/bluetooth/hci0/device
journalctl -b -k -g 'Bluetooth|btusb|firmware|usb.*reset|suspend'
journalctl -b -u bluetooth.service
```

**2. 对齐同一次发现或断连。** 在一个终端运行 `sudo btmon -T -i 0`，另一个终端打开
`bluetoothctl`。关闭其他主动扫描面板，分别执行
`scan le`、`scan off`、`scan bredr`、`scan off`，每次重新让目标进入对应模式。用 `info <目标地址>`
读 BlueZ 现有记录。在 `busctl --system tree org.bluez` 查实际设备对象路径，再用
`busctl --system introspect org.bluez <对象路径> org.bluez.Device1`
查看各属性。LLSync 优先验证 LE 广播。做设备访问测试时，只对已获授权的目标按其使用文档发起连接或配对。对音频故障同时执行
`wpctl status -n`、`journalctl --user -b -u wireplumber.service`。需要附 HCI 抓包时，先筛查设备标识、密钥、凭证和应用数据再分享。[btmon 手册](https://github.com/bluez/bluez/blob/5.87/doc/btmon.rst)
· [BlueZ Adapter1](https://github.com/bluez/bluez/blob/5.87/doc/org.bluez.Adapter.rst) ·
[WirePlumber Bluetooth](https://pipewire.pages.freedesktop.org/wireplumber/daemon/configuration/bluetooth.html)

**3. 做单变量复测。** 优先用已知正常的标准外设和目标外设各试一次，再分别比较另一主机或控制器、2.4
GHz 干扰、电源事件及旧／新系统版本。记录指定时间内的发现耗时、断链次数和失败阶段。若证据指向 USB 运行时挂起，读出对应 USB 设备目录（例如
`/sys/bus/usb/devices/1-9`）的 `power/control` 和 `power/runtime_status`。在同一设备上临时将
`power/control` 从原值改成 `on`
做复测，完成后恢复原值。整机休眠仍要单独测试。A/B 确认后，才考虑限定 VID:PID 的持久规则或修复上游恢复路径。BlueZ
`ReconnectUUIDs`、`ReconnectAttempts`、`ResumeDelay`
适用于特定重连场景，按 5.87 配置注释核对触发条件。[内核 USB PM](https://www.kernel.org/doc/html/v6.18/driver-api/usb/power-management.html)
·
[btusb 实际重连回归修复](https://github.com/torvalds/linux/commit/4084286151fc91cd093578f615bfb68f9efbbfcb)
· [BlueZ 5.87 重连策略](https://github.com/bluez/bluez/blob/5.87/src/main.conf#L379-L408)

**4. 根据证据选择 NixOS 配置入口。** `hardware.enableRedistributableFirmware` 和 `hardware.firmware`
对应固件。`hardware.bluetooth.settings` 对应 BlueZ
`main.conf`。`services.pipewire.wireplumber.extraConfig`
对应音频角色、编解码器和匹配规则。内核与固件回归应保留旧 generation 再对照启动，Apollo 的引导代数限制见仓库内核说明。涉及系统蓝牙配置时确认实际
`bluetoothd` 重载时机，nixpkgs 蓝牙模块设置了
`restartIfChanged = false`。[nixpkgs 固件模块](https://github.com/NixOS/nixpkgs/blob/d5cc6833999746cffdfe0598f7bc801a57b887a9/nixos/modules/hardware/all-firmware.nix)
·
[nixpkgs 蓝牙模块](https://github.com/NixOS/nixpkgs/blob/d5cc6833999746cffdfe0598f7bc801a57b887a9/nixos/modules/services/hardware/bluetooth.nix)
·
[WirePlumber 模块](https://github.com/NixOS/nixpkgs/blob/d5cc6833999746cffdfe0598f7bc801a57b887a9/nixos/modules/services/desktops/pipewire/wireplumber.nix)
· [NixOS 内核策略](./nixos-kernel.md)

## Apollo 现场证据

- 本次只读核对得到 Linux `6.18.63`、BlueZ `5.87`、PipeWire `1.6.11`、WirePlumber `0.5.19`。`lsusb`
  显示 MediaTek `0e8d:0616`，`lsusb -t` 和 sysfs 确认 USB `1-9` 的蓝牙接口绑定
  `btusb`。`bluetoothctl show` 显示 `hci0` 已上电，`rfkill` 显示无软、硬阻断。另可枚举 PCIe MT7922
  Wi-Fi `14c3:0616`。运行系统固件目录中存在
  `mediatek/BT_RAM_CODE_MT7922_1_1_hdr.bin.zst`，内核日志记录 MediaTek 控制器固件 build
  time 和完成初始化。命令日志另有 Enhanced Setup Synchronous
  Connection 能力警告，故障关联需在耳机通话 profile 等实际场景对照。USB `power/control=auto`
  表示允许运行时挂起，是否与故障有关需要对照复现。[内核 MediaTek 初始化](https://github.com/torvalds/linux/blob/v6.18/drivers/bluetooth/btmtk.c)
  · [USB 电源管理](https://www.kernel.org/doc/html/v6.18/driver-api/usb/power-management.html)
- 仓库已有一次 30 秒主动扫描记录。两个陌生设备均为随机地址，BlueZ 始终无 `Name`，Noctalia
  5.5 显示地址形式的
  `Alias`。该观察支持这两条记录的显示归因。指定目标设备的发现、配对、断连、LLSync 鉴权和 Wi-Fi 配网仍缺实物验证。本次对照了实际命令及服务状态，未重新扫描或变更配对、蓝牙设置和系统配置。[Noctalia 调研记录](./noctalia-v5.md#蓝牙扫描列表仅显示地址)
  · [桌面蓝牙与音频模块](../modules/nixos/desktop/peripherals.nix)

## Apollo 的 Noctalia 蓝牙开关与桌面方案对照

用户在 Noctalia `5.5.0`（`6bcea59`）控制中心首页点击 **Bluetooth**
后，设备列表没有打开。这个按钮的左键按 Noctalia 缓存切换电源，右键进入 Bluetooth 标签。左侧导航的蓝牙图标也能进入该页。独立的顶部原生
`bluetooth`
小部件使用相反的鼠标键，本机顶栏配置由托盘与控制中心提供入口。[首页按钮源码](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/src/shell/control_center/shortcut_registry.cpp#L76-L95)
·
[顶部 Bluetooth 小部件](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/docs/user/bar/widgets/bluetooth.mdx)
· [本机顶栏配置](../home/linux/gui/base/noctalia/config/config.toml)

### 本次故障证据

| 读取位置                                             | Apollo 实际结果                                                                                                                                                                                                           |
| ---------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| BlueZ 的 `org.bluez.Adapter1` 及 `GetManagedObjects` | `/org/bluez/hci0` 同时报告 `Powered=true`、`PowerState=on`，`rfkill` 无软、硬阻断。                                                                                                                                       |
| `bluetoothctl` 主动扫描                              | 扫到具名的 `OPPO Enco Free4`，并从 `Device1` 读到 `audio-headset`、A2DP Audio Sink 和 Handsfree。该次读取显示未配对、未连接。                                                                                             |
| Noctalia 蓝牙详情与 `noctalia msg bluetooth-status`  | 详情提示 `Bluetooth is off`，IPC 返回 `off`。该命令直接读取 Shell 缓存的 `state().powered`。                                                                                                                              |
| 控制器已开启时请求 `noctalia msg bluetooth-enable`   | IPC 返回 `ok`，随后 Noctalia 仍为 `off`、BlueZ 仍为 `Powered=true`。显式开启走的是写 `Powered=true` 的路径。                                                                                                              |
| Blueman 和托盘                                       | `GetBluetoothStatus=true`、`GetVisibility=true`。Noctalia watcher 已登记 `/org/blueman/sni`，项目 `Id=blueman`、`Status=Active`。托盘菜单 **Devices…** 的 D-Bus 动作调用成功，Niri 截取的焦点窗口为 `Bluetooth Devices`。 |

Noctalia 详情根据自己的 `powered` 缓存显示关闭并禁用扫描。缓存为 `false` 时，首页左键向 BlueZ 请求
`Powered=true`。BlueZ
5.87 在设置值已等于当前值时直接返回成功，没有新的电源状态变更。这个成功回复也不会触发该版 Noctalia 主动重读，解释了为何点开关没有效果。Shell 通过初始
`GetManagedObjects` 和后续 `PropertiesChanged`
更新缓存。[Noctalia 详情显示条件](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/src/shell/control_center/tabs/bluetooth_tab.cpp#L921-L1000)
·
[Noctalia 状态和电源实现](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/src/dbus/bluetooth/bluetooth_service.cpp#L490-L639)
· [BlueZ 同值返回路径](https://github.com/bluez/bluez/blob/5.87/src/adapter.c#L3134-L3162)

本机日志把失同步追到一次唤醒。`bluetooth.service` 在 `20:20:05.257886` 记录
`Controller resume`，同一时间 Noctalia 主线程结束一次约 11.9 秒的渲染调用，`~/.cache/noctalia/noctalia.log.1`
在 `20:20:05.262` 记录 `adapter Powered -> false`。此后的 Noctalia 日志未见
`Powered -> true`。虽然开机时记录了
`logind sleep monitor active`，两次内核休眠恢复对应的可访问日志里均缺少 Noctalia 唤醒回调开头的
`system resumed; ...`。上游 #2843 在 Niri 上报告过同类症状，修复为收到 `PrepareForSleep(false)`
后立即刷新并于两秒后再刷新一次，`6bcea59`
已包含这段逻辑。仍需在复现时捕获该信号及 BlueZ 的属性变化，才能确定这次为何未同步。
[logind 信号订阅](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/src/dbus/logind/logind_service.cpp#L63-L70)
· [同类上游工单](https://github.com/noctalia-dev/noctalia/issues/2843) ·
[当前版唤醒回调](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/src/app/application_services.cpp#L1255-L1295)

当前运行的 BlueZ 配置为
`ControllerMode=dual`、`AutoEnable=true`，与仓库固定 nixpkgs 模块的默认值一致。`/var/lib/bluetooth`
持久化挂载受 `bluetooth.service` 的 `RequiresMountsFor` 保护。按本次开机单调时钟，挂载约
`6.931 s`，BlueZ 约 `10.473 s`，Noctalia 约
`18.973 s`。这些值支持本次启动的挂载和守护进程顺序。Noctalia IPC 读出的
`control_center.shortcuts`、`widget.tray`
及蓝牙选项，与仓库对应设置一致。[桌面 NixOS 模块](../modules/nixos/desktop/peripherals.nix) ·
[蓝牙持久化](../hosts/_shared/preservation.nix) ·
[固定 nixpkgs 蓝牙模块](https://github.com/NixOS/nixpkgs/blob/d5cc6833999746cffdfe0598f7bc801a57b887a9/nixos/modules/services/hardware/bluetooth.nix)
· [Noctalia 配置覆盖顺序](./noctalia-ipc.md#配置所有权与诊断)

### 恢复操作与耳机验收

- 在桌面未锁定时执行
  `systemctl --user restart noctalia.service`。新进程重新读取 BlueZ 后，`noctalia msg bluetooth-status`
  从 `off` 变为 `on`，BlueZ 始终为 `Powered=true`
  且守护进程 PID 未变。`noctalia msg panel-open control-center bluetooth`
  已验证可以打开设备页。此操作恢复当前会话，下一次休眠唤醒尚未复测。
- OPPO Enco Free4 已完成扫描、配对和连接。BlueZ 当时报告
  `Paired=yes`、`Bonded=yes`、`Trusted=yes`、`Connected=yes`，PipeWire 已将耳机设为默认输出，用户确认能正常使用。配对和音频路径均已验证。
- 听音乐时如果声音突然变成单声道，先查看音频 profile。此次连接后曾观察到 `16 kHz`
  单声道输出，与通话模式相符。媒体播放可用 **A2DP**
  立体声。需要通话时，可保留自动切换，或在应用中选择独立麦克风输入并使用耳机播放。当前设备可正常使用，音频策略无需改动。
  [WirePlumber 蓝牙角色与编解码器](https://pipewire.pages.freedesktop.org/wireplumber/daemon/configuration/bluetooth.html)

### 公开 NixOS 配置对照

| 实际样本                 | 蓝牙与桌面方案                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Apollo                   | Niri＋Noctalia，系统启用 `hardware.bluetooth`、`services.blueman`、PipeWire／WirePlumber。`powerOnBoot` 用 nixpkgs 默认的 `true`，已实际生成 `AutoEnable=true`。 [桌面模块](../modules/nixos/desktop/peripherals.nix)                                                                                                                                                                                                                                                                            |
| `shourovrm/nixos-config` | Noctalia 系统模块显式启用相同的蓝牙和 Blueman 选项，并写出 `powerOnBoot=true`。 [固定提交](https://github.com/shourovrm/nixos-config/blob/15808b37aa6f7c7d761c47177b9e7b0823796fef/modules/nixos/noctalia-system.nix)                                                                                                                                                                                                                                                                            |
| `iynaix/dotfiles`        | 启用 BlueZ 与 Blueman、明确 `powerOnBoot=true`、给 Noctalia 添加同类型蓝牙快捷按钮并持久化 `/var/lib/bluetooth`。 [固定提交](https://github.com/iynaix/dotfiles/blob/c9b90614016155c2f41d756c43d096b39147b1ef/modules/hardware/bluetooth.nix)                                                                                                                                                                                                                                                    |
| `snowarch/iNiR`          | Niri 桌面套件默认启用同样的 `hardware.bluetooth`、Blueman 和 PipeWire／WirePlumber。 [固定提交](https://github.com/snowarch/iNiR/blob/28365436c2a00d083d29503aacfc0b5b321d67c6/nix/nixos-module.nix)                                                                                                                                                                                                                                                                                             |
| `sodiboo/system`         | Niri＋Waybar 使用同一 BlueZ 系统开关，配对工具选用终端 `bluetuith`，音频用 PipeWire 并单独设定 WirePlumber 策略。 [无线配置](https://github.com/sodiboo/system/blob/82416db7a8c81cc0d5e447643afcae48424028cb/personal/wireless.mod.nix) · [音频配置](https://github.com/sodiboo/system/blob/82416db7a8c81cc0d5e447643afcae48424028cb/personal/pipewire.mod.nix) · [Waybar 配置](https://github.com/sodiboo/system/blob/82416db7a8c81cc0d5e447643afcae48424028cb/personal/waybar.mod.nix#L64-L85) |

样本证明这些声明在其他配置中实际使用。它们没有提供 Apollo 控制器或 Noctalia 失同步问题的运行验证。[nixpkgs Blueman 模块](https://github.com/NixOS/nixpkgs/blob/d5cc6833999746cffdfe0598f7bc801a57b887a9/nixos/modules/services/desktops/blueman.nix)

### Apollo 上可用的入口

1. **现有 GUI。** `blueman-manager` 直接打开 **Bluetooth Devices**。顶部栏托盘当前为
   `drawer=true`、`pinned=[]`，所以平时只显示抽屉入口。展开后点 Blueman 的
   **Devices…**。希望常驻时可用托盘的 **Pin**，对应声明为 `[widget.tray]` 下的
   `pinned = ["blueman"]`。已用实时 D-Bus 核对 `blueman`
   是本机托盘项目 ID。[本机托盘配置](../home/linux/gui/base/noctalia/config/config.toml) ·
   [Noctalia 托盘文档](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/docs/user/bar/widgets/tray.mdx)
2. **桌面备选。** 当前 nixpkgs 已打包 GTK4/libadwaita 的 `overskride`
   0.6.6，可用于扫描、配对和管理连接，项目说明当前无托盘支持。`adw-bluetooth`
   1.2.0 也有正式 NixOS 模块，启用后增加一个用户 D-Bus daemon。终端可选 `bluetui` 0.8.2，系统自带
   `bluetoothctl` 适合直接核对控制器状态。切到 KDE
   Plasma 时可使用其原生 Bluedevil 集成。这些备选经过包和上游功能核对，本机实测使用的是 Blueman。
   [Overskride 上游](https://github.com/kaii-lb/overskride/tree/v0.6.6) ·
   [nixpkgs Overskride](https://github.com/NixOS/nixpkgs/blob/d5cc6833999746cffdfe0598f7bc801a57b887a9/pkgs/by-name/ov/overskride/package.nix)
   ·
   [adw-bluetooth 模块](https://github.com/NixOS/nixpkgs/blob/d5cc6833999746cffdfe0598f7bc801a57b887a9/nixos/modules/services/desktops/adw-bluetooth.nix)
   ·
   [nixpkgs Bluetui](https://github.com/NixOS/nixpkgs/blob/d5cc6833999746cffdfe0598f7bc801a57b887a9/pkgs/by-name/bl/bluetui/package.nix)
   ·
   [nixpkgs Plasma 蓝牙集成](https://github.com/NixOS/nixpkgs/blob/d5cc6833999746cffdfe0598f7bc801a57b887a9/nixos/modules/services/desktop-managers/plasma6.nix#L210-L213)
3. **Noctalia 上游诊断。** 用 `noctalia msg bluetooth-status` 与
   `busctl --system get-property org.bluez /org/bluez/hci0 org.bluez.Adapter1 Powered`
   同时采样。再次出现分歧时，记录首次出现的时间和此前的休眠、唤醒、适配器电源切换等事件。源码目前在启动和恢复时读完整快照，详情页本身依据缓存开启扫描。上游修复需能解释已开启时的缓存分歧，并通过蓝牙开关与恢复的实际复测。
   [Noctalia refresh 实现](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/src/dbus/bluetooth/bluetooth_service.cpp#L547-L590)

### 两副耳机的优化优先级

现场同时保存了 **Vitus45** 和 **OPPO Enco Free4**
两条配对及信任记录。OPPO 此前能播放，后来离线，Vitus45 则仍连接并作为默认输出，使用
`a2dp-sink`。尝试只为 OPPO 建立 A2DP 时，BlueZ 返回 `br-connection-page-timeout`，日志记录该地址
`Host is down (112)`。这是经典蓝牙建链失败。BlueZ 用该名字表示
`EHOSTDOWN`，Linux 将多个 HCI 状态映射到这个 errno。同期没有与 OPPO 超时同一时刻的 USB 重置或控制器恢复记录。早期
`Unknown disconnection value: 19`
属于 BlueZ 管理事件日志，相关记录也没有标出地址。精确 HCI 状态和最初断链原因仍需设备对应的 HCI 事件确认。[BlueZ 错误映射](https://github.com/bluez/bluez/blob/5.87/src/error.c#L144-L158)
· [Linux HCI 错误映射](https://github.com/gregkh/linux/blob/v6.18.63/net/bluetooth/lib.c#L67-L84) ·
[BlueZ 管理事件原因映射](https://github.com/bluez/bluez/blob/5.87/src/device.c#L3889-L3929)

| 优化项                          | 适用条件与影响                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| ------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 固定 Blueman 入口               | 可选的日常易用性改进。托盘已验证，`pinned = ["blueman"]` 可让管理器常驻。Noctalia 状态显示失同步时仍能通过这个入口管理设备。 [Noctalia 托盘文档](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/docs/user/bar/widgets/tray.mdx)                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| 关闭 Noctalia 额外的主动回连    | **仅在开机或唤醒后回连慢、经常连接到闲置设备时优先试。** Apollo 显式启用了 `connect_when_enabled=true`。Noctalia 在启动、上电和恢复后逐个尝试未连接的已配对可信设备。改为上游默认的 `false` 会跳过 Shell 发起的这轮操作，仍可使用 BlueZ 与耳机自身的回连和手动连接。上游在 Niri、BlueZ 5.87、MT7922 上验证了关掉该队列可消除对已关机外设的额外连接超时。此次 OPPO 手动连接超时与该队列的关系未获证实。 [Noctalia 回连配置](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/docs/user/services/bluetooth.mdx) · [上游实测与修改](https://github.com/noctalia-dev/noctalia/pull/4873) · [BlueZ 重连策略](https://github.com/bluez/bluez/blob/5.87/src/main.conf#L377-L407) |
| 只在问题重现时打开连接通知      | `connection_notifications=true` 可提示外部连接变化，便于记下时间、区分哪副耳机掉线。当前为 `false`，通知设置只改变可见反馈。 [Noctalia 通知实现](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/src/dbus/bluetooth/bluetooth_service.cpp#L899-L917)                                                                                                                                                                                                                                                                                                                                                                                                                     |
| 音乐用 A2DP，按需使用独立麦克风 | 现场 WirePlumber 的优先策略已是 `quality`，麦克风触发的通话模式自动切换为 `true`，Vitus45 已在 A2DP 使用。若只在会议时觉得音质下降，可以在会议应用里用独立麦克风。蓝牙 `Connected` 状态和音频输出目标分别验证。 [WirePlumber 音频策略](https://pipewire.pages.freedesktop.org/wireplumber/daemon/configuration/settings.html#bluetooth-autoswitch-to-headset-profile)                                                                                                                                                                                                                                                                                                                                           |

OPPO 官方商城规格确认国行 Enco
Free4（ETED1）支持双设备连接。若只有同时使用 Apollo 和手机时掉线，可在相同距离和场景下对比 OPPO 只连 Apollo 以及同时连两台主机的表现。手机端若提供双连开关，可用于这组对照。设备当前是否启用双连、手机是否接入和固件版本均未读取。
[OPPO 官方商城规格](https://www.opposhop.cn/cn/web/products/33454.html)

若之后出现多个设备一起掉线并伴随控制器重置，再单独验证 USB
autosuspend。当前控制器保持上电且另一副耳机能播放，BlueZ 全局重连、内核和固件参数留待有相应证据时再调。此次调研未重连设备或改动运行配置。
[内核 USB 电源管理](https://www.kernel.org/doc/html/v6.18/driver-api/usb/power-management.html)

[llsync-guide]:
  https://github.com/tencentyun/iot-link-ios/blob/48278e519378bb5ede8922c46e05237355772e42/doc/%E9%A1%B9%E7%9B%AE%E8%BE%85%E5%8A%A9%E6%8C%87%E5%8D%97/LLSync%20%E8%93%9D%E7%89%99%E5%8D%8F%E8%AE%AE%E6%8E%A5%E5%85%A5%E8%A6%81%E7%82%B9%E8%AF%B4%E6%98%8E.md
