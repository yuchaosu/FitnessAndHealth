# 轻记健康（FitnessAndHealth）

个人用 iOS 健康记录 App：饮食、运动、训练计划，与 Apple 健康双向同步。所有数据保存在本机（SwiftData），不上云。

## 运行

```bash
brew install xcodegen      # 仅首次
xcodegen generate          # 修改 project.yml 或增删文件后重新生成
open FitnessAndHealth.xcodeproj
```

- **模拟器**：选择 iPhone 模拟器，⌘R。
- **真机**：Target → Signing & Capabilities → Team 选你的 Apple ID（免费账号即可，7 天后需重新安装），连上 iPhone，⌘R。首次需在 iPhone「设置 → 通用 → VPN 与设备管理」信任开发者。
- 测试：⌘U，或 `xcodebuild test -scheme FitnessAndHealth -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`

## 功能与算法

| 功能 | 实现 |
|---|---|
| 基础代谢 | Mifflin-St Jeor 公式（身高、体重、年龄、性别） |
| 运动消耗 | MET × (个人 BMR / 24) × 小时；跑步/步行用 ACSM 方程按配速修正 MET，骑行按速度分档 |
| 饮食目标 | 日常消耗（不含运动）± 目标调整：减脂 −500、增肌 +300；蛋白质按体重 1.4–1.8 g/kg |
| 食物库 | 约 170 种常见食物/家常菜，每 100 g 营养（中国食物成分表 + USDA） |
| 菜谱估算 | 本地解析配料用量（克/斤/两/个/碗/勺、中文数字），或交给 Claude 估算 |
| 拍照识别 | Claude 视觉模型 + 结构化输出，结果可逐项修改；API Key 存在钥匙串 |
| 训练计划 | 按目的（减脂/增肌/塑形/耐力）× 经验 × 每周天数 × 器械生成一周分化，含心率区间与进阶建议 |
| Apple 健康 | 写入体能训练、活动能量、饮食热量与三大营养素、体重；读取步数、活动能量、身高体重、其他设备的训练 |
