# 《凶手查案》Xcode 开发技术方案

> **版本**：v1.0  
> **创建日期**：2026-12-22  
> **开发环境**：Xcode 26.6 / Swift 6.3.3 / `arm64-apple-macosx26.0`  
> **核心理念**：多人联机像素推理 × 全员心里有鬼 × 物理级栽赃 × **引擎与剧本彻底分离（多场景可扩展）**

本方案用于指导后续全部开发工作。所有系统设计均基于以下两个约束：
1. **多场景量产能力**：[code_artifact.md](../code_artifact.md)（雨夜的黑松林山庄）只是 `01_black_pine_manor` 一个剧本包。新增第 2、第 10 个场景时，原则上**只新增剧本包目录与资源，不修改核心引擎代码**。
2. **联机一致性与低试错成本**：前期零服务器成本跑通本地与局域网联机，利用 Swift 6 `actor` 保证并发操作原子性，并通过传输层抽象保留未来跨平台（WebSocket）扩展能力。

---

## 一、游戏核心体验与工程目标

- **视角与美术**：斜俯视角 2D 像素风（剖面娃娃屋质感）+ 局部手电筒视野光圈遮罩（禁止全图透视）。
- **核心人数**：4～8 人开黑（最佳体验 6 人）。
- **一局节奏（约 12 分钟）**：
  1. `introElectDetective`（约 2 分钟）：发现第一具尸体 → 投票推举首任“主查侦探”（握有搜身/开锁/查验特权）。
  2. `freeRoam`（约 6 分钟）：自由移动、各做见不得光的私密任务、擦证据、偷塞栽赃、撞破现场勒索，穿插随机大事件（停电+闪电剪影、随机反锁、迟到法医电报）。
  3. `roundtable`（可穿插/最终约 4 分钟）：摇铃开庭、大头立绘拍桌甩证、侦探豪赌搜身（搜错丢徽章+小丑红鼻+可被弹劾）、投票指认。
  4. `replaySummary`：天亮警笛破门 → **20 倍速全图快闪回放 + 爆笑批注** → 专属损人称号结算。
- **反无聊机制**：
  - 全员各怀鬼胎且任务刻意互相冲突；
  - 死亡/关禁闭不挂机（地下室敲水管、通风口偷窥、鬼魂轻微搞事）。

---

## 二、总体技术选型

| 层级 | 技术选型 | 选型理由 |
| :--- | :--- | :--- |
| **2D 像素渲染** | **SpriteKit** | Xcode 原生、零第三方依赖、编译快；`SKTexture.filteringMode = .nearest` 锁死锐利像素；自带粒子系统与 `SKShader`（闪电双色调滤镜）。 |
| **UI 与庭审交互** | **SwiftUI**（叠加在 SpriteKit 之上） | 大厅、私密任务卡、大头立绘拍桌庭审、证物卡槽、勒索弹窗、结算面板开发效率高，动效灵活。 |
| **规则核心层** | **纯 Swift Package（无 UI 依赖）** | 不 `import SpriteKit / SwiftUI / AppKit`，`swift test` 秒级跑完；房主/服务端直接复用同一份逻辑代码。 |
| **网络同步层（分阶段）** | 1. `LoopbackTransport`（同进程调试）<br>2. `BonjourTransport`（`Network.framework` 局域网/本机多开）<br>3. `GameCenterTransport`（`GKMatch` 远程好友免服务器）<br>4. 预留 `WebSocketTransport`（未来跨 Windows/网页） | 通过 `NetworkTransport` 协议解耦传输细节，后续切换联机方案或做跨平台无需重写规则层。 |
| **音频系统** | `AVAudioEngine` | 雨声循环、雷鸣、木地板脚步、拍桌重击、心跳过速动态混音；后期可按玩家距离做空间衰减。 |
| **语音方案** | 前期使用外部语音软件；后期接入 `AVAudioEngine` 近距离语音或 LiveKit SDK | 避免早期在回声消除与权限上消耗精力，先验证核心玩法乐趣。 |
| **数据与测试** | `Codable` + JSON / `Swift Testing` | 剧本包、地图数据、回放日志统一使用 JSON；核心规则与剧本合法性由自动化测试保障。 |

---

## 三、工程目录与模块划分

```text
MurdererDetective/
├── MurdererDetective.xcodeproj          # Xcode App 工程（首发调试 macOS，保留 iOS 适配）
├── docs/
│   └── TECHNICAL_PLAN.md                # 本开发技术方案
├── App/                                 # SwiftUI 外壳与界面层
│   ├── Views/
│   │   ├── LobbyView.swift              # 建房 / 加入 / 选择剧本包
│   │   ├── GameContainerView.swift      # SpriteKit 画布 + HUD 叠加
│   │   ├── RoundtableView.swift         # 大头立绘拍桌庭审 / 搜身 / 弹劾 / 投票
│   │   ├── BlackmailSheet.swift         # 撞破现场后的勒索 / 圆谎抉择
│   │   └── ReplaySummaryView.swift      # 20x 回放批注气泡 + 称号结算
│   └── Input/
│       └── InputAdapter.swift           # 统一动作抽象（Mac 键鼠 / 后续 iOS 虚拟摇杆）
│
├── Packages/
│   ├── GameCore/                        # 【纯 Swift】权威规则引擎（无 UI 依赖）
│   │   ├── MatchEngine.swift            # Swift actor，单点串行仲裁所有指令
│   │   ├── Models/                      # 玩家、角色、房间、证物、标签、痕迹、事件
│   │   ├── Systems/
│   │   │   ├── EvidenceSystem.swift     # 拾取/擦拭/烧毁/塞口袋/伪造/换鞋/拨钟
│   │   │   ├── VisibilitySystem.swift   # 2D 射线视野计算（服务端防透视裁剪）
│   │   │   ├── EventDirector.swift      # 随机大事件调度（停电闪电/反锁/电报）
│   │   │   ├── RoundtableSystem.swift   # 侦探特权、搜身反杀、弹劾、投票、结局
│   │   │   └── ReplayRecorder.swift     # 压缩位置快照 + 高光事件流
│   │   ├── Scenario/                    # ScenarioPack 数据模型 / 加载器 / 校验器
│   │   └── Bot/
│   │       └── BotRunner.swift          # 测试用 AI 假人（模拟多人跑满整局）
│   │
│   ├── GameNet/                         # 网络协议与传输层
│   │   ├── Protocol.swift               # ClientPacket / ServerPacket / seq / version
│   │   ├── NetworkTransport.swift       # 统一传输接口
│   │   ├── LoopbackTransport.swift      # 单进程内存联机（调试用）
│   │   ├── BonjourTransport.swift       # Network.framework + Bonjour 自动发现
│   │   └── GameCenterTransport.swift    # 后期接入 GameKit GKMatch
│   │
│   └── GameRender/                      # SpriteKit 像素渲染层
│       ├── WorldScene.swift             # 地图/门/容器/家具/角色插值渲染
│       ├── LightingFogNode.swift        # 手电光圈 + 停电黑幕 + 白眼珠
│       ├── FootprintLayer.swift         # 地面脚印/血迹环形缓冲层
│       ├── CharacterNode.swift          # 像素小人 + 身体破绽像素叠层
│       ├── LightningShader.fsh          # 0.2 秒冷白/藏青双色调闪电剪影滤镜
│       └── ReplayScene.swift            # 整图缩略 20 倍速回放渲染
│
└── Scenarios/                           # 【多场景扩展核心】独立剧本包资源
    ├── 01_black_pine_manor/             # 剧本 01：雨夜的黑松林山庄
    │   ├── scenario.json                # 角色、死者、私密任务、冲突对、结局规则
    │   ├── map.json                     # 房间、墙体线段、门、衣柜、暗道、电闸、壁炉
    │   ├── events.json                  # 专属事件（停电+闪电、迟到法医电报等）
    │   ├── dialogues.json               # 回放批注模板、称号规则、庭审台词
    │   └── assets/                      # 像素瓦片、角色精灵、大头立绘、音效
    ├── 02_night_train/                  # 预留：跨海卧铺火车
    └── 03_cruise_ship/                  # 预留：迷雾豪华邮轮
```

### 关键架构约束
- `GameCore` **禁止**依赖 `SpriteKit`、`SwiftUI`、`AppKit`、`UIKit`。
- `GameRender` 只负责**消费状态快照并渲染**，禁止直接修改游戏规则状态。
- `App` 层的键盘/摇杆输入全部通过 `InputAdapter` 转译为统一的 `GameCommand` 发往 `GameNet`。

---

## 四、核心系统技术设计

### 1. 权威主机状态机（Swift 6 `actor`）
- 对局引擎 `actor MatchEngine` 运行在房主（Host）端，固定 **20 Hz**（`50ms`）逻辑 Tick；渲染层保持 **60 FPS** 线性插值平滑移动。
- 所有玩家操作均为显式指令 `GameCommand`，经 `MatchEngine` 单点串行仲裁后广播结果，彻底杜绝并发竞态（如两人同一毫秒锁柜子与塞凶器导致道具复制/丢失）。
- **状态流转**：
  `lobby` → `introElectDetective` → `freeRoam` ⇄ `roundtable` → `replaySummary` → `lobby`
- **防透视裁剪**：服务端在广播快照前，先通过 `VisibilitySystem` 计算每个玩家的可见区域；不可见玩家不传精确身份与位置。停电闪电触发时，仅短暂下发**无身份 ID 的剪影坐标**。

### 2. 万能「证物标签」与物理栽赃系统
所有凶器、私密道具与线索共用同一数据结构，不为单个剧本道具硬编码分支：

```swift
public struct EvidenceItem: Codable, Identifiable, Sendable {
    public let id: String                 // 如 "silver_letter_opener", "blue_diamond"
    public var displayName: String
    public var location: ItemLocation     // .floor(roomId, x, y) / .container(id) / .player(id) / .destroyed
    public var tags: Set<EvidenceTag>     // .bloody / .burned / .powder / .wineStain / .fakeOwner(id) / .tampered
    public var trueOwnerId: String?
    public var lastTouchedBy: String?
    public var visibilityHint: String?
}
```

典型操作全部转化为原子标签变更：
- **擦血迹**：清除地板血迹记录或移除道具 `.bloody` 标签；
- **壁炉烧病历**：`location` 置入壁炉 → 加 `.burned` → 操作者挂身体破绽 `.sootSmoke`；
- **贴身塞赃物**：原子操作修改 `location = .player(targetId)`，并写入回放事件流；
- **偷换鞋子**：修改角色 `shoeType`，后续落下的地面脚印形状随之改变；
- **拨慢挂钟**：修改场景全局时间偏移 `clockOffsetSeconds`，伪造时间证据；
- **假血包 / 伪造印章**：通过通用道具效果类型 `itemEffect` 在剧本 JSON 中配置。

### 3. 像素脏痕迹与角色外显破绽
- **地面痕迹 (`FootprintLayer`)**：固定上限环形缓冲区（默认 **300 条**）记录 `{ id, x, y, angle, shoeType, color, opacity, createdAt }`。踩过血/红酒/粉末后接下来 8 步自动衰减落印，避免内存增长。
- **角色破绽 (`VisualStain: OptionSet`)**：包括 `[.bloodSleeve, .sootSmoke, .whitePowder, .wineSplash, .crookedHat, .bandAid]`。`CharacterNode` 根据位掩码在对应像素位叠画 2～3px 亮色子精灵或小粒子。

### 4. 局部光圈视野与闪电剪影
- **2D 可见多边形（Visibility Polygon）**：由 `map.json` 自动抽取墙体线段表（室内小地图约 30～80 条线段，单次计算 `< 0.1ms`）。
- **三种光照模式**：
  - 正常照明：低饱和深色遮罩 + 玩家暖黄手电光圈；
  - 停电状态：极小光圈 + 暗处偶尔闪动的白色像素眼珠；
  - 雷暴闪电（0.2 秒）：全屏切换冷白/藏青双色调 `SKShader`，显示远处持物剪影。

### 5. 圆桌庭审、私密勒索与出局交互
- **实证拍桌**：玩家打出一件持有的证物卡，触发屏幕震动 + 像素大字，同时公开证物标签供众人反查来源。
- **豪赌搜身与弹劾**：仅“主查侦探”可强行搜身/搜房；若搜错清白玩家，自动剥夺徽章、附加 `clownNose` 视觉标记并开启全员弹劾。
- **私密勒索**：撞破对方脏活时可发起限时私聊交易（仅双方可见），并记录为回放高光事件。
- **地下室与鬼魂搞事**：被关地下室者可透过通风口偷看、敲水管发声或拉电闸；受害者死亡前有 2 秒临终抓痕反应，死后成为受限鬼魂（冷却后触发响留声机、闪灯等轻量提示）。

### 6. 20 倍速快闪回放（事件驱动，不录视频）
- `ReplayRecorder` 每 **0.5 秒**记录一次全员压缩坐标快照（12 分钟 ≈ 1440 帧），并按时间顺序追加关键事件（`steal` / `wipe` / `plant` / `blackmail` / `lock` / `blackout` / `kill` / `vote`），单局 JSON 体积仅几百 KB。
- 结算时 `ReplayScene` 缩放到全图一屏，以 **20 倍速**（约 36 秒）重演，并在高光时间戳弹出由 `dialogues.json` 模板生成的爆笑批注，最后根据统计指标颁发称号（如“影帝级侦探”“冤种天花板”“帮凶而不自知”）。

---

## 五、多场景剧本包规范（`ScenarioPack`）

每个剧本包位于 `Scenarios/<scenario_id>/`，必须包含以下 4 份 JSON 与资源目录：

| 文件 | 职责 | 关键字段 |
| :--- | :--- | :--- |
| `scenario.json` | 剧本元数据、角色、任务与结局 | `id`, `title`, `minPlayers`, `maxPlayers`, `matchDurationSec`, `victim`, `roles[]`（含 `shoeType`、`secretObjective`、`conflictWith`）, `items[]`（初始位置与标签）, `endings[]` |
| `map.json` | 物理空间与交互点 | `gridSize`, `rooms[]`, `wallSegments[]`, `doors[]`（含锁属性）, `containers[]`, `fixtures[]`（壁炉/挂钟/总电闸/通风口）, `spawnPoints[]`, `roundtableAnchor` |
| `events.json` | 专属突发事件池 | `id`, `type`（`blackout_lightning` / `random_lock` / `late_telegram`）, `triggerWindowSec`, `durationSec`, `payload` |
| `dialogues.json` | 演出文案与称号规则 | `replayTemplates`（按事件类型映射批注）, `titleRules[]`（称号判定条件与文案）, `roundtablePrompts` |

### 剧本合法性校验器（`ScenarioValidator`）
启动与单元测试阶段必须通过以下校验：
1. 所有引用 ID（房间、门、容器、道具、角色）真实存在且无重复；
2. 所有主要房间经由门或暗道连通，无死胡同或不可达任务点；
3. 每个角色至少拥有 1 条可执行私密任务，且目标道具存在合法初始位置；
4. 所有 `conflictWith` 关系双向/目标有效，结局条件覆盖默认兜底结局。

---

## 六、像素美术与资源规范

统一规范以避免后续多场景风格割裂或返工：
- **基础瓦片尺寸**：`16 × 16` px（渲染时开启 `.nearest` 最近邻缩放）；
- **角色小人精灵**：`16 × 24` px（站立 / 行走 4 帧 / 擦地 / 拖麻袋动作）；
- **圆桌大头立绘**：`64 × 64` px（常态 / 慌张出汗 / 冷笑 / 小丑红鼻 4 态）；
- **配色原则**：环境采用低饱和暗色（深褐、墨绿、冷灰）；血迹、蓝钻、红酒、火光、手电光、纽扣采用高对比亮色。
- **前期占位策略**：M1～M3 阶段优先使用程序化生成的锐利像素占位图快速验证手感，玩法定型后再统一替换为精修美术资源。

---

## 七、分阶段开发里程碑与验收标准

### M1 — 工程骨架与剧本包规范
- [ ] 搭建 Xcode 工程与 `GameCore` / `GameNet` / `GameRender` 三个 SPM Package 骨架；
- [ ] 完成 `ScenarioPack` 数据模型、`ScenarioLoader` 与 `ScenarioValidator`；
- [ ] 将 [code_artifact.md](../code_artifact.md) 完整转化为 `Scenarios/01_black_pine_manor/` JSON；
- [ ] 通过单元测试：剧本合法性校验、`MatchEngine` 基础状态流转、6 人并发操作原子性测试。

### M2 — 核心玩法闭环原型（单机 + AI Bot）
- [ ] 实现 `WorldScene`、`LightingFogNode`、`FootprintLayer`、`CharacterNode`（占位像素图）；
- [ ] 跑通移动、开门、手电视野、血脚印/擦拭、物品拾取与塞口袋、摇铃简单投票；
- [ ] 通过 `LoopbackTransport` 接入 5 个 `BotRunner`，完整跑通一局至结局。

### M3 — 局域网真联机
- [ ] 实现 `BonjourTransport`（`Network.framework`），支持建房、自动发现、断线重连基础处理；
- [ ] 完成 Mac 双开 / 同 Wi-Fi 多设备实测，验证 20 Hz 快照同步与 60 FPS 插值平滑度；
- [ ] 压测并发抢物品、同时锁门/开门无状态错乱。

### M4 — 黑松林山庄完整体验
- [ ] 落地 6 名角色全部私密任务与冲突机制、撞破勒索弹窗；
- [ ] 落地停电 + 闪电双色调剪影、随机反锁、迟到法医电报；
- [ ] 落地地下室 / 鬼魂轻量交互、SwiftUI 大头立绘拍桌庭审、搜身丢徽章+弹劾；
- [ ] 落地 `ReplayRecorder` + `ReplayScene` 20 倍速快闪回放与称号结算；
- [ ] 补齐基础雨声/雷声/脚步/拍桌音效。

### M5 — 多场景验证与发布准备
- [ ] 新增精简第 2 场景（如 `02_night_train`），验收“**不改引擎代码、仅新增剧本包即可运行**”；
- [ ] 视目标受众接入 `GameCenterTransport`（Apple 生态远程联机）或 `WebSocketTransport`（跨平台）；
- [ ] 评估接入 iOS 虚拟摇杆适配、近距离空间语音与正式像素美术资源替换。

---

## 八、关键风险与预留决策

1. **跨平台范围**：`Network.framework` / `GameKit` 默认仅覆盖 macOS / iOS / iPadOS。若未来需要与 Windows / 网页玩家联机，需启用预留的 `WebSocketTransport` + 轻量服务端（`GameCore` 纯 Swift 可复用）。
2. **Swift 6 严格并发**：所有跨线程消息模型统一遵循 `Sendable`；状态修改集中收口到 `actor MatchEngine`。
3. **联机好玩度风险**：代码测试只能保证不崩，**M3/M4 后务必组织 4～6 名真人朋友开黑试玩**，依据真实笑点与翻车频率调整任务时长、停电间隔和庭审倒计时。
