<div align="center">

# 轻记健康

**个人自用的 iOS 饮食 + 训练记录 App**

[![Platform](https://img.shields.io/badge/platform-iOS%2018%2B-lightgrey?logo=apple)](https://developer.apple.com/ios/)
[![Swift](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)](https://swift.org)
[![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF?logo=swift&logoColor=white)](https://developer.apple.com/xcode/swiftui/)
[![SwiftData](https://img.shields.io/badge/storage-SwiftData-34C759)](https://developer.apple.com/xcode/swiftdata/)
[![HealthKit](https://img.shields.io/badge/HealthKit-sync-FF2D55?logo=apple&logoColor=white)](https://developer.apple.com/health-fitness/)
[![Xcode](https://img.shields.io/badge/Xcode-27.2-147EFB?logo=xcode&logoColor=white)](https://developer.apple.com/xcode/)
<br>
[![Tests](https://github.com/yuchaosu/FitnessAndHealth/actions/workflows/tests.yml/badge.svg)](https://github.com/yuchaosu/FitnessAndHealth/actions/workflows/tests.yml)
[![Dependencies](https://img.shields.io/badge/dependencies-none-brightgreen)](#工程信息)
[![Offline](https://img.shields.io/badge/data-on--device%20only-34C759)](#联网与隐私)
[![LLM](https://img.shields.io/badge/LLM-optional%20(photo%20only)-8E8E93)](#拍照识别可选)
[![Top language](https://img.shields.io/github/languages/top/yuchaosu/FitnessAndHealth)](https://github.com/yuchaosu/FitnessAndHealth)
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

[功能](#功能) · [使用说明书](docs/USER_GUIDE.md) · [计算方法](#计算方法) · [联网与隐私](#联网与隐私) · [工程信息](#工程信息)

<img src="docs/screenshots/01-home.png" width="200"> <img src="docs/screenshots/02-calendar-week.png" width="200"> <img src="docs/screenshots/12-session.png" width="200"> <img src="docs/screenshots/08-recipe.png" width="200">

</div>

## 特点

- **饮食到食材粒度**：鸡蛋·水煮 3 颗、鸡腿·去皮·熟 1 个、米饭·生米 100 g，生熟、带皮去皮、煎炒煮分开计算。
- **自制菜谱按"锅"记**：每次做饭自动带出上次的食材，只改克数；一锅可以分几顿吃。
- **成品食物离线识别**：拍营养成分表在本机识别，并给出高脂、高糖、高钠分析；也可以扫条码。
- **训记式训练模式**：逐组记录重量和次数，显示上次成绩，组间休息倒计时，并统计个人纪录和容量。
- **约 140 个动作**：每个动作都有要领、注意事项和常见错误，配精细的人体肌群图。
- **杠铃轨迹分析**：在本机逐帧跟踪视频，输出轨迹、次数和杠铃速度。
- **日历总结**：日 / 周 / 月 / 年，仿「健身」App 的圆环，给出吃多了还是吃少了、和上个周期比有没有进步，以及下一阶段的建议。
- **经期记录**：预测月经期、卵泡期、排卵期和黄体期，并按阶段给出训练与饮食建议。
- **与 Apple「健康」双向同步**；**所有数据只保存在手机上**。

> 详细操作步骤见 **[使用说明书](docs/USER_GUIDE.md)**。

## 功能

### 首页

今天「还可以吃」多少 = 饮食目标 + 运动消耗 − 已摄入。首页还显示三大营养素进度、「健康」中的步数和活动能量、今日训练计划；女性用户另有经期阶段卡片。

<img src="docs/screenshots/01-home.png" width="260">

### 日历与总结

日 / 周 / 月 / 年四种视图，每个视图都分「锻炼」和「饮食」两部分。

- **圆环日历**：外圈是运动消耗占运动目标的比例，内部饼图是饮食摄入占饮食目标的比例。超过 100% 时，外圈继续绕第二圈，饼图叠加红橙色。
- **锻炼**：训练天数、时长、消耗、人体肌群图（练得越多颜色越深）、消耗趋势、下一阶段训练建议。
- **饮食**：
  - 热量和三大营养素饼图，可以超过 100%；
  - 能量来源和餐次分布；
  - **吃多了 / 吃少了**，以及**主要热量来源**；
  - 下一阶段建议，具体到数量，例如「每天少吃约 200 千卡 ≈ 1.1 碗米饭」。
- **对比**：周比上周、月比上月；年视图比去年和上半年。每项标出进步或退步。

| 周 | 月 | 年 |
|:-:|:-:|:-:|
| <img src="docs/screenshots/02-calendar-week.png" width="240"> | <img src="docs/screenshots/03-calendar-month.png" width="240"> | <img src="docs/screenshots/04-calendar-year.png" width="240"> |
| **饮食分析** | **日视图** | |
| <img src="docs/screenshots/05-calendar-diet.png" width="240"> | <img src="docs/screenshots/06-calendar-day.png" width="240"> | |

### 饮食

- **食材粒度**：每行都是「食材 · 状态 + 数量 + 单位」，点状态标签切换生/熟、去皮/带皮、水煮/煎/炒/炸等。单位在克和颗、个、碗、勺之间切换时，克数保持不变。
- **食物库**：约 170 种常见食物和家常菜，营养数据来自《中国食物成分表》和 USDA。
- **自制菜谱**：
  - 每次做饭记为「一锅」，新做一锅时自动带出上次的食材，只需改克数；
  - 菜谱用量更新为这一次的，之前每一锅都保留；
  - 一锅可以分几顿吃（按份数或按称好的熟重），显示已吃和剩余份数。

| 饮食记录 | 新做一锅（带出上次的食材） | 选择状态 |
|:-:|:-:|:-:|
| <img src="docs/screenshots/07-diet.png" width="240"> | <img src="docs/screenshots/08-recipe.png" width="240"> | <img src="docs/screenshots/09-food-variant.png" width="240"> |

### 成品食物：营养成分表与条码

- **拍营养成分表**：Apple Vision 在本机识别文字，再按国标 GB 28050 规则解析。支持每 100 克和每份两种标注，千焦自动换算千卡，并校验能量与三大营养素是否对得上。
- **扫条码**：查询 Open Food Facts 公共数据库，只发送条码号。
- **成分分析**：
  - 脂肪、糖、钠的红绿灯评级；
  - 高蛋白、低脂、低糖等营养声称；
  - 一份占你每日目标的比例。

识别结果可以保存为「我的食物」，以后直接搜索使用。

<img src="docs/screenshots/10-label.png" width="260">

### 拍照识别（可选）

这是 App 中**唯一**使用大语言模型的功能，默认隐藏，在设置里填入 Kimi（Moonshot AI）API Key 后才出现。识别结果会拆成食材行，并尽量对应到本地食物库（同一种食材使用本地营养数据），可以逐行修改。

### 训练模式

- **逐组记录**：
  - 记录重量 × 次数（计时类记秒数，有氧记距离和时长）；
  - 组可以标成热身组、递减组或力竭组；
  - 显示上次同一组的成绩，点一下即可填入；
  - 「加一组」会复制上一组。
- **组间休息倒计时**：完成一组后自动开始，可以加减 15 秒或跳过。每个动作能单独设时长，锁屏时也会推送提醒。
- **结束训练**：汇总时长、组数、容量、消耗和破纪录的动作，生成运动记录并同步「健康」。
- 训练计划中的某一天可以一键「开始训练」，自动带出当天的动作和组数。

| 运动 | 训练模式 |
|:-:|:-:|
| <img src="docs/screenshots/11-workout.png" width="240"> | <img src="docs/screenshots/12-session.png" width="240"> |

### 动作库

- 约 140 个动作，按部位（胸、背、肩、腿、臀、手臂、核心、全身、有氧…）和器械（杠铃、哑铃、器械、绳索、史密斯、壶铃、自重…）分类。
- 每个动作都有目标肌群（人体图高亮）、动作要领、**注意事项**、常见错误和呼吸方式。
- **动作历史**：最大重量、估算 1RM、单次最大容量和趋势图。
- 可以新建和编辑自己的动作。
- **部位训练统计**：本周各部位组数、近 8 周组数与容量、近 30 天训练频率。

<img src="docs/screenshots/13-exercise-detail.png" width="260">

### 杠铃轨迹分析

1. 从侧面拍摄训练视频，在第一帧点选杠铃片中心，按杠铃片直径（默认 45 cm）标定。
2. Apple Vision 在本机逐帧跟踪杠铃。
3. 输出：
   - 叠加在视频上播放的轨迹；
   - 水平偏移、行程、自动计次；
   - 每次的平均速度、峰值速度和速度损失。

在训练模式中，杠铃类动作可以直接发起分析，结果关联到这次训练。

### 训练计划

按健身目的（减脂 / 增肌 / 塑形 / 提升耐力）、训练经验、每周天数、每次时长、能否去健身房，生成一周计划。计划包括分化方式、组数次数、休息时间、心率区间和进阶建议；减脂计划还会估算达到目标体重需要几周。

<img src="docs/screenshots/14-plan.png" width="260">

### 经期（女性）

- 记录经量和症状，和「健康」中的经期数据双向同步。
- 按最近最多 6 个周期预测下次月经、排卵日和易孕窗口，日历用颜色区分月经期、卵泡期、排卵期、黄体期。
- 按所处阶段给出训练和饮食建议。
- 预测仅供参考，不能用于避孕或医学诊断。

<img src="docs/screenshots/15-cycle.png" width="260">

### Apple 健康

| 写入 | 读取 |
|---|---|
| 体能训练、活动能量、距离 | 步数、活动能量 |
| 饮食热量、蛋白质、碳水、脂肪 | 身高、体重 |
| 体重 | 其他设备（如 Apple Watch）的体能训练 |
| 经期 | 经期、基础体温、排卵测试结果 |

在本 App 中删除记录时，会同时删除本 App 写入「健康」的对应数据；从「健康」导入的原始数据不会被修改或删除。

## 计算方法

| 项目 | 方法 |
|---|---|
| 基础代谢 BMR | Mifflin-St Jeor 公式（身高、体重、年龄、性别） |
| 日常消耗（不含运动） | BMR × 活动系数（1.2–1.6）；运动另外累加，避免重复计算 |
| 运动消耗 | MET × (个人 BMR / 24) × 小时，即按个人静息代谢校正的 MET；MET 取自 Compendium of Physical Activities |
| 配速修正 | 跑步、步行用 ACSM 方程按速度计算 MET；骑行按速度分档 |
| 训练消耗 | 各动作估算时长加权的平均 MET × 实际训练时长 |
| 饮食目标 | 减脂 −500 千卡（不低于 BMR，且男性不低于 1500、女性不低于 1200 千卡）、增肌 +300、耐力 +100；蛋白质 1.4–1.8 g/kg，脂肪供能 22–27%，其余为碳水 |
| 1RM | Epley 公式：重量 × (1 + 次数 / 30) |
| 心率区间 | Tanaka 公式：最大心率 = 208 − 0.7 × 年龄 |
| 减重周数 | 体重差 × 7700 千卡/kg ÷ 每周热量缺口 |
| 周期预测 | 最近最多 6 个周期的平均值（排除 21–45 天以外）；排卵日 = 下次月经前 14 天 |

## 联网与隐私

所有记录保存在手机上的 SwiftData 数据库中，**不上传到任何服务器**。只有以下两种情况会联网：

| 功能 | 发送的内容 | 发送给 |
|---|---|---|
| 菜品拍照识别（可选） | 照片和你填写的补充说明 | Kimi API（Moonshot AI，国际版 api.moonshot.ai / 中国版 api.moonshot.cn） |
| 扫条码查询 | 条码号 | Open Food Facts |

API Key 保存在本机钥匙串，不随 iCloud 同步。

---

## 工程信息

| 项目 | 说明 |
|---|---|
| 开发工具 | Xcode 27.2（iOS 27 SDK） |
| 最低系统 | iOS 18.0，iPhone，竖屏 |
| 技术栈 | Swift 5 · SwiftUI · SwiftData · Swift Charts · HealthKit · Vision · VisionKit · AVFoundation |
| 工程生成 | [XcodeGen](https://github.com/yonaskolb/XcodeGen)，配置在 `project.yml` |
| 第三方依赖 | 无 |

### 构建与运行

```bash
brew install xcodegen      # 仅首次
xcodegen generate          # 修改 project.yml 或增删源文件后重新生成
open FitnessAndHealth.xcodeproj
```

- **模拟器**：选择 iPhone 模拟器后按 ⌘R。模拟器构建不签名，「健康」相关功能不会生效；实时扫条码也需要真机，模拟器上可以手动输入条码号。
- **真机**：在 Target → Signing & Capabilities 中把 Team 选为你的 Apple ID（免费账号可用，7 天后需要重新安装），连上 iPhone 后按 ⌘R。第一次运行需要在 iPhone「设置 → 通用 → VPN 与设备管理」中信任开发者。
- **实时预览**：打开带 `#Preview` 的文件（如 `CalendarView.swift`），按 ⌥⌘↩ 打开画布。预览使用内存中的演示数据。

### 测试

每次推送到 `main` 或 `feature/**` 分支、以及每个 Pull Request，都会通过 [GitHub Actions](.github/workflows/tests.yml) 在 `xcode-27` 运行环境（Xcode 27.2，iPhone 18 Pro 模拟器 iOS 27.2）上自动运行全部测试，并检查 `FitnessAndHealth.xcodeproj` 与 `project.yml` 是否一致。本地运行：

```bash
xcodebuild test -project FitnessAndHealth.xcodeproj -scheme FitnessAndHealth \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

共 36 个测试，覆盖：
- 热量计算、食材状态与单位换算；
- 营养成分表解析、条码数据解析、拍照识别结果映射；
- 训练容量与 1RM、动作库完整性、训练计划生成；
- 杠铃轨迹指标，以及用合成视频做的端到端跟踪；
- 周期预测；
- 人体图渲染。

### 调试用启动参数（仅 Debug 构建）

在 Scheme → Run → Arguments 中添加：

| 参数 | 作用 |
|---|---|
| `-seedDemo YES` | 数据库为空时生成约 14 个月的演示数据，不写入「健康」 |
| `-startTab N` | 启动后打开第 N 个标签（0 首页、1 日历、2 饮食、3 运动、4 计划） |
| `-calendarKind day\|week\|month\|year` | 日历默认视图 |
| `-calendarScrollTo exercise\|diet` | 日历滚动到锻炼或饮食部分 |
| `-debugScreen session\|library\|recipe\|food\|label\|cycle` | 直接打开训练模式 / 动作详情 / 新做一锅 / 单个食物 / 成分分析 / 经期界面 |

README 中的截图就是用这些参数在 iPhone 18 Pro 模拟器上生成的。

### 目录结构

```
FitnessAndHealth/
├── App/            入口、标签页、调试界面直达
├── Models/         SwiftData 模型：个人资料、饮食、运动、训练、菜谱、自建食物和动作
├── Data/           内置数据：食物库、动作库、动作指导
├── Services/       计算与业务逻辑：热量、统计分析、训练计划、成分表解析、条码、HealthKit、AI 识别
├── Views/          Today / Calendar / Diet / Workout / Plan / Profile / Components
└── Features/
    ├── BarPath/    杠铃轨迹：跟踪、指标计算、界面
    └── Cycle/      经期记录与周期预测
FitnessAndHealthTests/   单元测试与渲染测试
docs/                    使用说明书、截图
project.yml              XcodeGen 工程配置（权限说明、HealthKit 能力等）
```

## 许可证

[MIT](LICENSE)
