# 引擎、协议与录像兼容性

修改 `client-qt/engine/`、客户端协议/录像代码、`gframe/` 的复用部分或子模块版本前，读取相关章节。运行环境见 [开发指南](development.md#windows-构建与运行)，后台操作边界见 [AGENTS.md](../AGENTS.md)。

## 架构边界

- `client-qt/src/` 为自研 C++ 模型、资源、账号、协议及播放控制；命名空间 `sidera`。界面位于 `client-qt/qml/`，QML 模块 `Sidera.Client`。
- `SideraYGO.exe` 管理独立的 `SideraEngine.exe`；运行包中两者应位于同一目录。
- `gframe/` 的服务器、卡组、录像和 LZMA 实现仍被引擎复用。旧 GUI 不进入默认 Sidera 构建，但不能据此删除上游实现。
- `ocgcore/`、`script/` 是固定提交的上游子模块。以当前 Git gitlink 为实际版本，不因排障或品牌调整顺手升级，不批量替换 `ygo`、`YGOPRO_HEADLESS`、协议标识或版权名称。

## 协议与用户数据

保持 MyCard 接口、YGOPRO 网络协议、YDK/YRP、资源目录语义及旧用户配置迁移兼容。当前默认网络协议值 `0x1362` 可由 `--protocol-version` 指定；修改前核对代码与目标服务，不以历史文档代替当前事实。

涉及用户配置迁移时，读取 [开发交接的兼容说明](DEVELOPMENT_HANDOFF.md#6-兼容与后续注意事项) 和 [迁移验收](MIGRATION_VALIDATION.md)：保留中间版本退出登录状态，不覆盖已有最终配置，不重新导入已退出账号，不删除旧数据。测试使用独立设置与不透明密文；不输出敏感内容。

### 从录像查看卡组

录像库按先攻和后攻分别保存 YRP 开局的主卡组和额外卡组，沿用起手预览的卡号映射。点击玩家的卡组名后，组卡器按常规顺序排列一份独立副本，无需重建对局。录像不含副卡组，该区留空。查看时不创建 YDK，不切换首页卡组。返回录像库时保留筛选和列表位置。回归见 `tst_replay_deck.qml`。

### 录像视频导出

Windows 回放面板默认以 1.5 倍速导出，也可单独选择视频倍速。用进度条定位后点击起点和终点，两个步号都包含在片段内。导出使用点击时的视角，保留回放中的双方昵称、手牌和其他可见信息。文件放在系统「视频」下的 `Sidera YGO` 目录，重名自动编号。关闭回放可继续导出，退出客户端会取消任务。

`ReplayVideo` 复制本次重建的缓存，独立进程使用临时设置、离屏软件渲染和本地卡库。先按原步号重建到起点前，截断终点后的消息，再按回放时序推进动画。选择用的内部提示不额外停顿，仍可逐步查看。音效由 miniaudio 离线混音，不采集桌面、系统音频或麦克风，不含背景音乐。

系统 Media Foundation 编码 H.264 和 AAC。根据时长预留音轨和封装空间，低码率时从 720p 降到 540p。导出后按实际字节数校验，超过 30,000,000 字节会降低码率重试，无法满足时提示缩短片段或提高倍速，不截断视频。缺少 Windows 媒体功能时仍可正常回放。

视频中的牌桌居中，从首帧起使用 Tab 展开的牌堆布局，隐藏详情、对局记录和回放控件。离屏时钟持续推进，避免 Qt 的动画计时器在空档后跳过下一段攻击或胜负播报。每帧处理延迟删除事件，清除已经落地的飞牌副本。

用 `-Replay build/dev-data/validation.yrp` 运行 Build 或 Package，`exportReplayVideo` 在临时目录检查取消、重名、退出回放后继续编码、视频和音频轨道。选段边界、批量移动和时序见 `replayClipUsesInclusiveStepsAndFrameTime`、`replayVideoAnimationAfterIdle`，面板和成片布局见 `test_zzzReplayVideoRange`、`test_zzzReplayVideoTable`。

### 场上卡名与指示物

场上查询的 `QUERY_CODE` 用来查原卡和卡图，`QUERY_ALIAS` 是核心 `get_code()` 返回的当前主卡名编号。两者分开保存。当前编号和原卡、规则别名均不同且名称不同时，表侧卡显示现名，悬停同时列出原名。未收录时只提示卡名已变更。盖放、隐藏或换区会清除旧标记。查询未提供的额外兼用名不从卡文猜测。

指示物按同一实例上各类正数数量求和，悬停数字按类显示。素材单独计数。用 `liveDetailsUseCurrentValuesAndCounterNames` 和 `currentNameResetsOnSetAndLeave` 检查增量查询及重置，用 `test_fieldCounterBadges` 和 `test_crowdedFieldStatus` 检查悬停和双方视角的排版。

### 联机操作等待

客户端成功写出对局回答、先后攻选择或投降后，超过 500 毫秒仍未收到下一条完整对局消息时，在中央格显示「等待服务器响应」。满一秒显示已等秒数，满三秒转为橙色，已在房间内的玩家可在提示旁手动发送 `/tip`。这条聊天命令保留输入草稿，不会重发对局操作。收到对局消息（含对方行动通知）、服务器错误或连接断开时立即清除，不等动画播放。聊天、计时和观战人数变化不影响计时。猜拳需要双方选择，不计入等待。

等待时长只反映本次操作后的消息间隔，无法区分本地网络延迟和服务器处理耗时。提示不会重发操作。用 `duelReplyWaitFollowsGamePackets` 检查收包和断线，用 `test_zLiveLayoutAndGraveRefresh` 检查点击整理手牌后的提示、布局和恢复。

### 批量移动与提示

- 练习、联机和自动播放录像时，已收到的连续三张及以上同方向、同原因的移动可合并播放。除手牌与牌堆间移动外，双方怪兽区和魔陷区的卡移往同类牌堆或手牌也可一起离场。按消息原序更新实例，保留起始场格、表示形式、破坏或解放动效及最终入堆顺序。相邻起飞最多错开 36 ms，整批最多错开 300 ms，只播放一次对应音效。多张抽牌也限制起飞间隔的总和。单张移动不等后续收包。用 `batchEndPhaseFieldClearKeepsSlotsAndGraveOrder` 检查跨区离场和原因切换。
- 抽牌、操作请求、连锁等步骤分开处理。暂停录像后逐步前进仍按单条消息执行，跳转保留原步骤编号。LP 变化数字在滚动结束后保留约 1.3 秒，与下一步操作并行。以上动效均按录像倍速缩放。

### 手牌选区与取消

- 手牌中等级 1–4 的怪兽通常召唤或盖放、从手牌发动普通魔陷时，先在客户端选择未占用且未禁用的格子。主阶段、战斗阶段和连锁询问均保留原指令。右键或点「取消」回到原操作，不发送指令、不放弃连锁，也不新增练习撤销点。点定格子才提交。
- 规则 4 及以上的「在灵摆区域发动」只预选左右两端。场地魔法、脚本另有手牌效果或指定区域的魔陷、高星怪兽与特殊召唤沿用引擎流程。盖放魔陷保留引擎自带的取消。
- 只有紧接着的强制单格请求与提示卡号、手牌实例、玩家、区域种类和格子都匹配，客户端才自动回答。换题、区域限制或重试时按引擎实际请求处理。已提交的发动、解放与费用不能通过取消放置撤销。
- 多选卡片或区域尚未满足确认条件时，右键撤回最近一次本地点选。空选后按请求权限取消，已可确认的选卡保留右键确认。
- 用 `handActivationWaitsForPlaceAndRestoresChain`、`handActivationDistinguishesSpellsAndHandEffects` 和 `monsterSetWaitsForPlaceAndChecksServerPrompt` 检查联机收发、限制与重试。用 `test_zMonsterSetCancelBeforePlacement`、`test_rightClickUndoesIncompleteCardsAndPlaces` 检查练习中的右键、取消按钮、实际落点、撤销和多选顺序。

### 练习撤销

撤销按玩家提交的操作回退。引擎返回完整记录，客户端将每道历史询问与对应的实际回答配对，按当时的选项还原召唤目标、落点和逐张选材的顺序。重建期间不发送回答，只显示最后一道询问。当前的时点设置从后续询问开始生效。同调试选只针对最后一道符合条件的询问，完整记录和增量记录都可触发。

用 `test_undoRestoresPositionInChosenZone` 核对撤销后在原格改选守备和局数记录，用 `test_parallelTunerChoicesStayLocal` 核对先点非调整再完成同调，用 `test_undoRestoresLinkMaterialOrder` 核对逐张撤回，用 `test_undoRestoresChainAfterTimingChange` 核对切到忽略后仍可撤回已经跳过的询问。

### 额外召唤与选材

- 客户端只在引擎明确允许取消的请求中提供「取消」。点按钮直接退出这次额外召唤。右键优先撤回最近一张同调预选素材，预选为空时再取消召唤。取消后回到场地，不自动打开额外列表。「完成」仍按引擎原意处理。
- 同调预选时可以先选非调整，也可以先选调整。按点选顺序记录素材，再点已选卡只撤回该张。换调整时保留能与新调整搭配的已选组合，不能搭配时从新调整重新选材。点齐后才把对应组合中的调整排到提交列表首位。
- 「锁缚龙 锁镰」等逐张选材的召唤会反复收到 `MSG_SELECT_UNSELECT_CARD`。用上次点选的卡片实例和新请求的已选列表核对连续性，保留召唤目标名到撤回、重选和可完成阶段。取消、完成或换题后清除。卡名只用于显示，不决定能否取消。回归用例为 `test_zzSynchroNameAcrossMaterialSteps`。
- 自由练习收到可取消的单选调整请求时，优先在隔离临时目录运行独立的 SideraEngine。按本局卡组、随机种子和响应历史还原，逐个尝试引擎给出的调整候选。只接受原问题一致、下一步直接要求同调合计、固定一张调整且其他素材都在我方怪兽区的结果。按实际素材贡献枚举可行组合。遇到不同流程或角色歧义时交给原引擎选择。试选不写入本局响应历史、录像和撤销点。
- 联机收到可取消的单选调整请求时，将双方已知场面和服务器给出的调整位置通过标准输入交给本机 SideraEngine 的 --synchro-probe。未知卡、手牌推测和禁止查看的墓地卡只占位。子进程按当前规则、玩家视角、区域位置和已同步的等级、属性、种族等重新建立场面，直接调用同调怪兽的特殊召唤手续，逐个尝试调整。不重放整局，不生成录像，不向服务器发送试选。
- 试算只处理固定一个调整、直接进入我方场上素材合计的流程。不能从快照复原全部临时限制或已适用的效果。引擎返回不同流程、候选不匹配时保留服务器步骤。联机试算启动失败或超过 800 ms 时，常规同调可沿用已有的脚本与有效等级预选。离房或换题立即作废未完成的试算。
- 点齐后只先提交调整。仅当紧随的同调合计请求与预选的玩家、必选调整、素材实例、卡号和合计条件相符，才按新索引提交剩余素材。否则停留在引擎的实际请求，已提交的调整无法回退。同调合计请求只显示「选择同调素材」，保留星数校验和其他效果的数值提示。练习中自动补交不会增加单独的撤销步骤。
- 融合、超量、连接及其他特殊流程沿用服务器给出的候选和撤选权限。再次点选可撤回的卡即可撤选。尚未满足条件时右键优先撤回最近一张，允许完成时保留右键确认。

回归覆盖联机下的玩家视角、等级变化、属性限制与换题，练习同调、两个同名调整的隔离试选、味美喵奖品作为磷回之三弦猫的调整时撤回与换选、误选科技属 超图书馆员后改选废品增速者、同名素材下标重排、意外提示及服务器拒绝响应。相关用例见 `networkSynchroUsesCurrentLevelAndMaterialScript`、`test_parallelTunerChoicesStayLocal`、`test_zzSynchroWithYummyTuners`、`practiceSynchroDraft`、`test_zReselectExtraMonster` 和 `synchroPreviewUsesNextRequestOnly`。

## 无界面引擎

`client-qt/engine/main.cpp` 使用 `QCoreApplication`，不创建桌面 UI：

- `--practice-live` / `--practice`：使用独立资源与请求文件进行练习。
- `--replay`：重建指定录像并输出结果。
- `--host`：建立本机房间，成功后输出 `READY`；父进程关闭 stdin 后结束后台服务，避免遗留无人管理的房间。

具体参数与生命周期以 `engine/main.cpp`、`engine_service.cpp` 和现有引擎测试为准。优先复用测试夹具，不把真实线上匹配当作本地验证。

## 分层验证

| 改动范围 | 对应验证 |
| --- | --- |
| 客户端数据模型/用户配置 | `client-qt/tests/model_test.cpp` |
| 资源下载、校验、解包与增量更新 | `client-qt/tests/resource_test.cpp`，另做官方资源实测 |
| MyCard 账号流程 | `client-qt/tests/mycard_test.cpp` 的模拟服务；线上检查需单独明确范围 |
| 网络协议 | `client-qt/tests/network_test.cpp`；旧 GUI/房间夹具缺失须报告跳过 |
| 练习、撤销、录像保存/重建 | `client-qt/tests/engine_test.cpp`，配置匹配的卡库与脚本 |
| 卡库结构/卡组分享 | `tests/card_data_compat_test.cpp`、`tests/deck_share_test.cpp` |
| 录像手牌可见性 | `tests/replay_hand_visibility_test.py` |
| 录像分析工具与消息边界 | `tests/replay_log_test.py`、`tests/replay_log_integration.py`，再读[录像工具说明](../tools/replay_log/README.md) |

日常 Build/Test/Package 入口覆盖 8 组 CTest（含资源与离屏启动流程）、程序包维护测试、Python discovery、手牌可见性和两个独立 C++ 回归；额外 native 分析桥接与 `replay_log_integration.py` 不在默认 Actions 内。计数和跳过项以本次日志为准。

`Replay` 本地配置或 `-Replay` 可指定匹配的外部 YRP；未提供时对应测试会跳过。通过少量样本不等于支持所有历史核心、卡片脚本或录像。

## 内容包与历史经验

- 卡库、脚本和核心需匹配；玩家原始录像只读，测试输出放在独立 build 目录。私有资源、录像和含双方手牌/玩家名的分析 trace 不入 Public 仓库。
- 录像分析器拒绝越过内容根目录的脚本 junction 和 ZIP/YPK 覆盖包。使用独立、已展开且脚本实际位于目录内的内容包，不放宽边界来绕过失败。
- 练习 UI 需要非空测试卡组；不直接写玩家卡组。MinGW 独立回归采用静态运行库，避免当前 PATH 中其他工具的 DLL 冲突。
- 调整打包时保留离屏插件与显式 CRT 部署，并在不含 Qt SDK 搜索路径的进程中验证。历史 Qt/MSVC、可选 DX/翻译提示与其他硬件后端状态见交接文档，不能把警告存在等同于测试失败，也不能把软件渲染通过等同于全硬件验收。
- 保留 GPL、上游署名和第三方声明。公开二进制发行前核实素材授权与对应源码/Qt 插件清单；不自动发布正式 Release。
