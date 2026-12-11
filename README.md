<div align="center">

<img src="docs/images/icon.png" width="112" alt="紫律图标">

# 紫律

**你的自律我来记录，你的每一天我都在意**

个人自用的 iOS 饮食 + 训练记录 App，附带 Apple Watch 训练模式。所有记录只保存在手机上。

[![Tests](https://github.com/yuchaosu/ZiLv/actions/workflows/tests.yml/badge.svg)](https://github.com/yuchaosu/ZiLv/actions/workflows/tests.yml)
[![Release](https://img.shields.io/github/v/release/yuchaosu/ZiLv?color=7354E8&label=release)](https://github.com/yuchaosu/ZiLv/releases)
[![iOS](https://img.shields.io/badge/iOS-18%2B-7354E8?logo=apple)](https://developer.apple.com/ios/)
[![watchOS](https://img.shields.io/badge/watchOS-11%2B-7354E8?logo=apple)](https://developer.apple.com/watchos/)
[![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20SwiftData-F05138?logo=swift&logoColor=white)](https://developer.apple.com/xcode/swiftui/)
[![Privacy](https://img.shields.io/badge/data-on--device%20only-34C759)](SECURITY.md)
[![License](https://img.shields.io/badge/license-All%20rights%20reserved-red)](LICENSE)

[功能一览](#功能一览) · [截图](#截图) · [使用说明书](docs/USER_GUIDE.md) · [隐私](#隐私) · [信息使用说明](SECURITY.md) · [开发](#开发)

</div>

<p align="center"><img src="docs/images/hero.png" alt="紫律：iPhone 与 Apple Watch 界面"></p>

## 功能一览

<table>
<tr>
<td width="50%" valign="top">

**🥗 食材粒度的饮食记录**<br>
鸡蛋·水煮 3 颗、鸡腿·去皮·熟 1 个、米饭·生米 100 g——生熟、带皮去皮、煎炒煮分开计算；约 180 种常见食物和家常菜。

</td>
<td width="50%" valign="top">

**🍳 自制菜谱按「一锅」记**<br>
新做一锅自动带出上次的食材，只改克数；一锅可以分几顿吃，之前每一锅都保留。

</td>
</tr>
<tr>
<td valign="top">

**🏷️ 成分表与条码，中美两套标准**<br>
拍营养成分表在本机识别（中国 GB 28050 / 美国 FDA Nutrition Facts），歪着拍也能读；扫条码查 Open Food Facts。

</td>
<td valign="top">

**🍔 快餐官方营养数据**<br>
McDonald's、Popeyes、Five Guys、Raising Cane's 共 515 个菜品，按份量点选即可记录。

</td>
</tr>
<tr>
<td valign="top">

**🏋️ 训练模式 + 约 140 个动作**<br>
逐组记录重量和次数、显示上次成绩、组间休息倒计时；每个动作都有要领、注意事项和肌群图。

</td>
<td valign="top">

**⌚ Apple Watch 训练**<br>
在手表上选计划中的一天，逐组记录、组间休息；练完自动同步回 iPhone，没同步的会提醒。

</td>
</tr>
<tr>
<td valign="top">

**📅 日历圆环与总结**<br>
日 / 周 / 月 / 年视图，外圈是运动、内部饼图是饮食（可超过 100%）；对比上一周期，给出下一阶段建议。6 套配色可选。

</td>
<td valign="top">

**📋 训练计划：自动生成或自定义**<br>
按目的、经验、每周天数生成一周计划；每一天、每个动作都可以自己改，改完同步到手表。

</td>
</tr>
<tr>
<td valign="top">

**📈 杠铃轨迹分析**<br>
在本机逐帧跟踪训练视频，输出轨迹、自动计次、平均与峰值速度。

</td>
<td valign="top">

**🌸 经期与阶段预测**<br>
预测月经期、卵泡期、排卵期和黄体期，按阶段给出训练与饮食建议。

</td>
</tr>
<tr>
<td valign="top">

**❤️ 与 Apple「健康」自动同步**<br>
双向同步训练、能量、饮食、体重、体脂率（体脂秤）、经期；也可以手动「立即同步」。

</td>
<td valign="top">

**✨ 可选的大模型（Kimi）**<br>
菜品拍照识别、「用大模型优化建议」；默认关闭，自己填 Key，可查看每次调用的 token 用量。

</td>
</tr>
</table>

## 截图

### 首页与日历

首页圆环：紫色是饮食目标以内已吃的，浅橙色是运动换来的额外额度，深橙色是已经用掉的运动额度，超出预算时红色绕第二圈。

| 首页 | 日历 · 周 | 日历 · 月 | 日历 · 年 |
|:-:|:-:|:-:|:-:|
| <img src="docs/screenshots/01-home.png" width="200"> | <img src="docs/screenshots/02-calendar-week.png" width="200"> | <img src="docs/screenshots/03-calendar-month.png" width="200"> | <img src="docs/screenshots/04-calendar-year.png" width="200"> |
| **饮食分析** | **日视图** | **圆环配色** | |
| <img src="docs/screenshots/05-calendar-diet.png" width="200"> | <img src="docs/screenshots/06-calendar-day.png" width="200"> | <img src="docs/screenshots/20-palette.png" width="200"> | |

### 饮食

| 饮食记录 | 新做一锅 | 选择状态 | 成分表分析 | 快餐店 |
|:-:|:-:|:-:|:-:|:-:|
| <img src="docs/screenshots/07-diet.png" width="160"> | <img src="docs/screenshots/08-recipe.png" width="160"> | <img src="docs/screenshots/09-food-variant.png" width="160"> | <img src="docs/screenshots/10-label.png" width="160"> | <img src="docs/screenshots/16-restaurant.png" width="160"> |

### 训练

| 运动 | 训练模式 | 动作详情 | 训练计划 |
|:-:|:-:|:-:|:-:|
| <img src="docs/screenshots/11-workout.png" width="200"> | <img src="docs/screenshots/12-session.png" width="200"> | <img src="docs/screenshots/13-exercise-detail.png" width="200"> | <img src="docs/screenshots/14-plan.png" width="200"> |

### Apple Watch 与经期

| 本周计划 | 逐组记录 | 组间休息 | 经期 |
|:-:|:-:|:-:|:-:|
| <img src="docs/screenshots/17-watch-plan.png" width="200"> | <img src="docs/screenshots/18-watch-training.png" width="200"> | <img src="docs/screenshots/19-watch-rest.png" width="200"> | <img src="docs/screenshots/15-cycle.png" width="200"> |

> 截图使用演示数据，在 iPhone 17 与 Apple Watch Ultra 模拟器上生成。快餐菜品在 App 中会显示官网图片（运行时加载，不随仓库分发），截图里换成了内置的开放许可配图。

## 隐私

所有记录都保存在手机上，**没有服务器、没有账号、没有统计分析或广告 SDK**。只有你主动使用以下功能时才会联网：

| 功能 | 发送的内容 | 发送给 |
|---|---|---|
| 菜品拍照识别（可选） | 照片和补充说明 | Kimi（Moonshot AI） |
| 用大模型优化建议（可选，默认关闭） | 该时段的统计数据（不含姓名、照片和逐条记录） | Kimi（Moonshot AI） |
| 条码查询 | 条码号 | Open Food Facts |
| 快餐店菜单 | 普通的图片请求 | 各餐厅官网图片服务器 |

完整说明（存储位置、权限用途、与「健康」和 Apple Watch 之间的数据）见 **[信息使用说明](SECURITY.md)**。

<details>
<summary><b>计算方法</b></summary>

| 项目 | 方法 |
|---|---|
| 基础代谢 BMR | Mifflin-St Jeor 公式；已知体脂率时参考 Katch-McArdle |
| 日常消耗（不含运动） | BMR × 活动系数（1.2–1.6）；运动另外累加，避免重复计算 |
| 运动消耗 | MET × (个人 BMR / 24) × 小时；MET 取自 Compendium of Physical Activities；跑步、步行用 ACSM 方程按速度计算 |
| 实时记录 | iPhone 或 Apple Watch 记录了消耗（基于心率）时优先使用设备数值 |
| 饮食目标 | 减脂 −500 千卡（不低于 BMR，且男性 ≥ 1500、女性 ≥ 1200）、增肌 +300、耐力 +100；蛋白质 1.4–1.8 g/kg，脂肪供能 22–27%，其余为碳水 |
| 饮食判断 | 摄入 >110% 偏多、<90% 偏少；供能比按中国膳食营养素参考摄入量或美国膳食指南（DGA）；美国标签按 FDA %DV（≤5% 低、≥20% 高） |
| 1RM | Epley：重量 × (1 + 次数 / 30) |
| 心率区间 | Tanaka：最大心率 = 208 − 0.7 × 年龄 |
| 减重周数 | 体重差 × 7700 千卡/kg ÷ 每周热量缺口 |
| 周期预测 | 最近最多 6 个周期的平均值（排除 21–45 天以外）；排卵日 = 下次月经前 14 天 |

</details>

## 开发

<details>
<summary><b>构建与运行</b></summary>

| 项目 | 说明 |
|---|---|
| 开发工具 | Xcode 27.2 |
| 最低系统 | iOS 18.0（iPhone）、watchOS 11.0 |
| 技术栈 | SwiftUI · SwiftData · Swift Charts · HealthKit · WatchConnectivity · Vision · VisionKit · AVFoundation |
| 工程生成 | [XcodeGen](https://github.com/yonaskolb/XcodeGen)，配置在 `project.yml`；`ZiLv.xcodeproj` 不在仓库中 |
| 第三方依赖 | 无 |

```bash
brew install xcodegen      # 仅首次
xcodegen generate          # 生成 ZiLv.xcodeproj（修改 project.yml 或增删源文件后也要重新运行）
open ZiLv.xcodeproj
```

- **真机**：在 ZiLv 和 ZiLvWatch 两个 target 的 Signing & Capabilities 中选择你的 Team，连上 iPhone 后按 ⌘R，手表 App 会一起安装。免费 Apple ID 签名 7 天后需要重新安装。
- **不用 Xcode**：[Releases](https://github.com/yuchaosu/ZiLv/releases) 中有未签名的 IPA，可用 AltStore、Sideloadly 等工具以自己的 Apple ID 重新签名后安装。
- **模拟器**：选 iPhone 模拟器按 ⌘R；「健康」和实时扫码需要真机。

</details>

<details>
<summary><b>测试</b></summary>

每次推送到 `main` 和每个 Pull Request，[GitHub Actions](.github/workflows/tests.yml) 都会先用 XcodeGen 生成工程，再在 iPhone 18 Pro 模拟器（iOS 27.2）上运行全部测试。本地运行：

```bash
xcodebuild test -project ZiLv.xcodeproj -scheme ZiLv \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

共 68 个测试，覆盖：

- 热量计算、食材状态与单位换算、快餐数据完整性、食物配图与许可信息；
- 营养成分表解析（中、美），以及用 Apple Vision 识别渲染出的标签图片（含倾斜、噪点和 10 个随机种子的鲁棒性测试）；
- 条码数据解析（联网查询测试默认跳过，`TEST_RUNNER_OFF_LIVE=1` 时运行）；
- Kimi 请求构造与响应解析、思考强度参数、建议优化发送的数据、拍照识别结果映射（含不重复计油）；
- 训练容量与 1RM、训练计划生成与编辑、手表同步载荷与去重；
- 杠铃轨迹指标与合成视频端到端跟踪、周期预测、人体图渲染、「健康」同步结果。

</details>

<details>
<summary><b>调试用启动参数（仅 Debug 构建）</b></summary>

在 Scheme → Run → Arguments 中添加：

| 参数 | 作用 |
|---|---|
| `-seedDemo YES` | 数据库为空时生成约 14 个月的演示数据（不写入「健康」） |
| `-startTab N` | 启动后打开第 N 个标签（0 首页、1 日历、2 饮食、3 训练、4 我的）；`-training_segment 0\|1` 训练页显示记录或计划 |
| `-calendarKind day\|week\|month\|year`、`-calendarScrollTo exercise\|diet` | 日历默认视图与滚动位置 |
| `-debugScreen …` | 直接打开某个界面：`session` `library` `recipe` `food` `label` `cycle` `restaurant` `credits` `palette` `planday` `profile` `aisettings` |
| `-debugRestaurant mcdonalds\|popeyes\|fiveguys\|canes` | 配合 `-debugScreen restaurant` 选择餐厅 |
| `-skipHealthAuth YES` | 跳过「健康」授权弹窗（iPhone 和手表） |
| `-screenshotMode YES`、`-noRemoteImages YES` | 截图用：隐藏调试关闭按钮；不加载快餐官网图片 |
| `-kimiSelfTest YES`（`-kimiSelfTestQuick YES`） | 用钥匙串中的 Key 真实调用 Kimi，结果和 token 用量写入系统日志 |
| `-autoWatchSync YES` | 出现「手表有未同步训练」提示时自动点「立即同步」 |
| 手表：`-watchSamplePlan YES`、`-watchScreen training\|rest\|summary` | 示例计划、直达训练 / 组间休息 / 总结界面 |
| 手表：`-watchSendTest YES`、`-watchHoldOutbox YES` | 生成一条训练发回 iPhone；不自动发送（模拟只在手表上） |

README 截图与展示图由 `tools/readme_images.py` 生成，App 图标由 `tools/make_icon.py` 生成。

</details>

<details>
<summary><b>目录结构</b></summary>

```
ZiLv/
├── App/            入口、标签页、调试界面直达
├── Models/         SwiftData 模型：个人资料、饮食、运动、训练、菜谱、自建食物和动作
├── Data/           内置数据：食物库、动作库、动作指导、快餐官方数据、食物配图
├── Services/       热量与统计、训练计划、成分表解析、条码、HealthKit、手表同步、Kimi
├── Views/          首页 / 日历 / 饮食 / 运动 / 计划 / 我的
└── Features/
    ├── BarPath/    杠铃轨迹：跟踪、指标计算、界面
    └── Cycle/      经期记录与周期预测
ZiLvWatch/          Apple Watch 训练模式 App
Shared/             iPhone 与手表共用的同步数据结构
ZiLvTests/          单元测试与渲染测试
docs/               使用说明书、截图、展示图
tools/              App 图标与 README 图片生成脚本
project.yml         XcodeGen 工程配置（权限说明、HealthKit 能力等）
```

</details>

## 许可证

版权所有，保留所有权利（见 [LICENSE](LICENSE)）：代码仅供查看，未经书面许可不得复制、修改、分发或商用。内置食物配图来自 Wikimedia Commons（CC0 / 公有领域 / CC BY / CC BY-SA，作者与许可见 App 内「图片来源与许可」）；快餐营养数据来自各餐厅官网，版权归各餐厅所有。
