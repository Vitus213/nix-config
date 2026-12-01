# Linux 中文字体选型调研

初次调研日期：2026-11-13；当时只调查，不修改字体或缩放。2026-12-01 补充当前主题与字体配置的归属、去重范围及保留例外。

## 本机现状

通过实际 `fc-match` 查询（中文加 `lang=zh-cn:charset=4e2d`），当前匹配为：

| 用途                        | 当前结果                                 |
| --------------------------- | ---------------------------------------- |
| 西文 sans-serif             | Source Sans 3                            |
| 中文 sans-serif / system-ui | LXGW WenKai Screen（霞鹜文楷屏幕阅读版） |
| 中文 serif                  | Source Han Serif SC（思源宋体）          |
| 中英文 monospace            | Maple Mono NF CN                         |

`modules/nixos/desktop/fonts.nix`
的 sansSerif 列表把文楷放在思源黑体之前；这只是 Fontconfig 的泛型分类，不会把楷体字形变成无衬线。全局抗锯齿开启，hinting 关闭。Niri 现场缩放为约 124.17%；不能不做对照就把模糊单独归因于字体或某个渲染设置。

用户明确偏好中文楷体，不希望为了处理发虚而直接更换成黑体。

## 字体项目的一手定位

### 霞鹜文楷屏幕阅读版

[官方说明](https://github.com/lxgw/LxgwWenKai-Screen/blob/main/Readme.md)明确：原版文楷 Regular 在 PC/Android 屏幕上偏细，因此屏幕版把原版 Medium 的字重属性标为 Regular，并调整度量。当前系统已经使用面向此场景的 Screen 版，不能把换回普通 Regular 当作增粗修复。官方对 macOS 另有显示模糊警告，不能把该警告直接套用到本机 Linux。

适合：偏好楷体的中文界面、聊天与阅读。是否觉得舒服仍取决于字号、行距和显示环境。

### Maple Mono NF CN

[稳定 v7 官方说明](https://github.com/subframe7536/maple-font/blob/v7/README_CN.md)定位为编码等宽字体；CN 版基于资源圆体覆盖中日韩字符，中英文宽度 2:1，便于代码和 Markdown 表格对齐。它的中文不是文楷风格。

适合：终端与代码。用户若要求代码中文也必须是楷体，应单独比较文楷的等宽款，不应把普通比例字体直接替换所有等宽用途。

## 对当前系统的建议

不建议因微信、Delta 两个应用的问题整体更换字体包。现有字体分工已有明确用途，优先处理应用自己的选择与回退：

- 保留中文界面/聊天的文楷屏幕版，并在不遵循系统字体的应用中明确选择它。
- 西文界面可继续使用 Source Sans 3；它不包含中文，不应被当作中文方案。
- 代码/终端继续使用有完整中文的等宽字族；Maple Mono NF CN 可避免只指定 JetBrains
  Mono 后再由应用猜中文回退。
- 思源宋体适合刻意选择的宋体阅读，但不应作为混乱回退的偶然结果。
- hinting、字重、字号和分数缩放应分别对照，不全局盲目叠加补丁；安装更多字体也不能代替修正 Delta 的配置。

Delta 现场配置把 UI、正文和代码都指定为 JetBrainsMono Nerd Font Mono；日志明确出现回退到 Source Han
Serif。系统中文默认匹配文楷不代表 Delta 已使用文楷。该调查尚未修改 Delta 设置。

## 社区样本的使用边界

公开 dotfiles 与讨论只能证明某作者在某个用途选择过某字族，不能据搜索排名、仓库 stars 或少数配置推算市场占有率。“适合用户”需要同时考虑其楷体偏好、阅读/编码用途及实际渲染。

## 已核对的社区实例

| 作者/环境                    | 实际用法                                                                  | 来源                                                                                                                                                                                                                |
| ---------------------------- | ------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ryan4yin / NixOS             | Source Sans 3 搭配文楷 Screen；中文黑体仅后备；等宽首选 Maple Mono NF CN  | [固定配置](https://github.com/ryan4yin/nix-config/blob/c44aa91e/modules/nixos/desktop/fonts.nix)                                                                                                                    |
| emoeem / Arch、Wayland、Niri | 界面 MiSans；衬线链用臻楷、文楷 Screen；等宽 Maple Mono Normal NF CN      | [固定配置](https://github.com/emoeem/fontconfig/blob/13e026c60ba3de44abefe136b0cb3d66dde96acf/fonts.conf)、[用途说明](https://github.com/emoeem/fontconfig/blob/13e026c60ba3de44abefe136b0cb3d66dde96acf/README.md) |
| wenjinnn / NixOS             | 界面 Ubuntu + Sarasa UI SC；等宽 CaskaydiaCove + Sarasa Mono SC           | [固定配置](https://github.com/wenjinnn/.dotfiles/blob/c7715a64d564fd4a809f5e02d777b4b605b42c09/modules/nixos/fonts.nix)                                                                                             |
| ManJack1 / NixOS             | 中文界面 Noto Sans CJK SC，衬线 Noto Serif CJK SC；安装文楷不等于设为默认 | [固定配置](https://github.com/ManJack1/NixOS/blob/c7b85f6d9ca898fe6f8bcebe377ea04b08394db1/modules/system/fonts.nix)                                                                                                |
| Arelia / Arch 中文论坛       | 无衬线 Sarasa Gothic SC、等宽 Sarasa Mono SC、衬线思源宋体                | [本人贴出的配置](https://forum.archlinuxcn.org/t/topic/15960/1)                                                                                                                                                     |

这些样本展示不同取舍，不构成使用率排行；其中 ryan4yin 的组合与当前仓库非常接近，不能把相似配置重复计为独立流行度证据。

[更纱官方说明](https://github.com/be5invis/Sarasa-Gothic#what-are-the-names)区分 UI/Gothic 与 Mono/Term/Fixed，不能只报“更纱”而不说明用途。[Noto CJK 官方仓库](https://github.com/notofonts/noto-cjk)也区分语言地区版本；中文默认宜明确 SC，不应让应用偶然选到其他地区字形。

## 版本与变体注意事项

- 文楷 Screen 的 Regular 已使用普通文楷 Medium 的笔画粗细，不应因标签是 Regular 就盲目统一加粗。普通文楷 Regular 可作同风格的细字重对照，但不是当前“发虚”的既定修复。
- 普通 Screen 不等于 Mono
  Screen；当前 Nix 包安装的是普通 Screen。若用户连代码中文也要求楷体，需单独评估文楷等宽款的编码体验，不能把现有 Maple 中文误称为文楷。
- Maple v7 基础字体有可变版本，但 CN / NF CN 是静态字重，不能把开发分支的 v8 特性写成本机已经具备。
- 文楷 Screen 没有对某个字号、分数缩放或渲染器作清晰度保证；推荐保留是基于用户偏好与用途，而非承诺换字体即可消除模糊。

变体依据：[文楷普通版](https://github.com/lxgw/LxgwWenKai)、[Screen 1.522 发布说明](https://github.com/lxgw/LxgwWenKai-Screen/releases/tag/v1.522)、[Maple 稳定 v7](https://github.com/subframe7536/maple-font/blob/v7/README_CN.md)。

## 当前主题与字体配置

`vars/theme.nix`（`myvars.theme`）是跨平台共享值的入口，只保存实际复用的 Catppuccin 名称、Mocha
flavor、Pink accent 与两者拼出的 `themeName`，以及 Maple Mono NF
CN 字族和终端默认 13pt。GTK 与 Kvantum 的变体名从这里派生，`GTK_THEME` 直接读取
`config.gtk.theme.name`。配色没有改变。

- Linux kitty 与 macOS Homebrew
  Ghostty 分别拥有自己的终端配置，共享字族与默认字号；Darwin 的 Ghostty 仍由
  `home/darwin/terminal.nix` 覆盖到 15pt。kmscon 只共享字族，保持自己的 14pt。
- 系统 Fontconfig 的 monospace 首选同一字族，保留 Source Han Mono 与 JetBrainsMono Nerd
  Font 后备；sans-serif 与 serif 的 Source Sans、文楷、思源顺序不变。
- Neovim 的 AstroNvim 目录继续为 out-of-store 链接。Home Manager 在目录旁生成
  `~/.config/nvim-theme.lua`，现有 Lua 结构通过 `lua/theme.lua`
  读取它；Lazy 安装主题、AstroUI 与 Catppuccin
  flavor 使用相同来源，透明背景不变。首次应用这次配置需先部署 Home
  Manager 生成该文件，再启动使用新 Lua 的 Neovim。
- Noctalia 在 `~/.config/noctalia/00-fonts.toml`
  生成共享字体基础层，覆盖原先明确设置的 Shell、系统监视、桌面与锁屏组件，并为本地 load/TOTP 插件提供同一字体。插件移除重复的
  `setFont`，使用宿主提供的组件字体。主 `config.toml`
  与插件继续为热编辑链接；在主配置中新增显式字体仍能覆盖基础层，GUI 的
  `~/.local/state/noctalia/settings.toml` 最后加载，继续具有最高优先级。

有意保留以下独立外观：Niri 的焦点环蓝色 `#7fc8ff`、边框橙色 `#ffc87f` 与灰色 `#505050`
留在可热编辑的 KDL；Noctalia 继续从壁纸生成动态配色；wemeet 的独立二进制主题不参与共享主题生成，本轮不修改其配置或二进制补丁。

### 字体包裁剪与必要后备

移除
`nerd-fonts.fira-code`、`nerd-fonts.iosevka`。证据包括仓库的应用字族声明、当前系统 Fontconfig 默认链与已安装 Fontconfig
2.18.3 的 alias 规则：未找到这两个字族的指定消费者。对本机两版已安装候选字体执行只读
`nix-store --query --referrers`，引用仅来自字体目录、字体缓存和字体缓存配置，没有应用软件包直接依赖。此结论覆盖声明配置和已安装依赖，不能推断用户在未受管应用中的手动字体选择。

保留
`nerd-fonts.jetbrains-mono`，它在系统 monospace 后备链有明确消费者，既有 Delta 调研也记录了实际选择。保留
`nerd-fonts.symbols-only`、`font-awesome` 与
`material-design-icons`：图标可通过私有区码位、泛型后备或应用内隐式选择使用，文本搜索没有引用不足以证明无消费者。

继续安装 Noto Sans、Noto Color Emoji 与 Noto CJK Sans，以及原有 DejaVu、FreeFont、Source
Han、文楷、Maple 等后备。Noto CJK 的 `Noto Sans CJK SC` 字族名与 Source
Han 不同，按精确名称回退的应用仍需要前者，不能因字形同源就删除。

`gtk.font = { name = "Noto Sans"; size = 11; ...; }` 继续保留。`fonts.fontconfig.enable = false`
仅关闭 Home Manager 用户级 Fontconfig 配置，不会关闭 GTK 的 `settings.ini`
或 dconf 字体设置；因此此前审计将它判断为“死配置”不成立。锁定版本的 Home Manager 明确将 `gtk.font`
继承给 GTK 3/4，并将 GTK 3 字体写入 `gtk-font-name`
和 dconf；同一字体包也在系统字体清单中，不意味着 GTK 的字体选择无效。

依据：[Home Manager GTK 总模块](https://github.com/nix-community/home-manager/blob/b787c48e2ec57a9d098f5c2721882a3bc1e16f97/modules/misc/gtk/default.nix)、[GTK 3 设置生成](https://github.com/nix-community/home-manager/blob/b787c48e2ec57a9d098f5c2721882a3bc1e16f97/modules/misc/gtk/gtk3.nix)、[Noctalia 5.5.0 配置加载顺序](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/docs/user/configuration/index.mdx)、[Noctalia 插件标签字体继承](https://github.com/noctalia-dev/noctalia/blob/6bcea5968d17b7750e27f19f1827dce1a31bbc98/src/shell/bar/widgets/plugin_widget.cpp)。

本轮仅阅读源码与已安装字体依赖，没有执行 build、eval、测试、lint、格式化或切换系统。集成后应检查生成的 GTK/Kvantum/终端配置、启动 Neovim，并检查 Noctalia 原有组件外观及 GUI
state 的覆盖顺序。
