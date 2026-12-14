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

### 额外召唤与选材

- 客户端只在我方选择额外卡组特殊召唤后、引擎明确允许取消的首个素材请求中提供「重选怪兽」。右键取消直接回场地，只有点击「重选怪兽」后才等新的主要阶段指令并打开额外列表，卡片和操作索引均来自新请求。「完成」不会当作「取消」。
- 常规同调的首个单选调整请求可在本地预选。客户端从当前脚本识别普通非调整条件，调整沿用服务器候选。按我方场上表侧怪兽的有效等级和实例枚举组合。场上素材自身的同调召唤手续和仅在额外卡组生效的等级规则不参与本次计算。引擎提供的调整无法全部解释、脚本有特殊素材限制或缺少必要信息时，保留原流程。「锁定调整」可主动切回引擎选材。
- 点齐后只先提交调整。仅当紧随的同调合计请求与预选的玩家、必选调整、素材实例、卡号和合计条件相符，才按新索引提交剩余素材。否则停留在引擎的实际请求，已提交的调整无法回退。同调合计请求只显示「选择同调素材」，保留星数校验和其他效果的数值提示。练习中自动补交不会增加单独的撤销步骤。
- 融合、超量、连接及其他特殊流程沿用服务器给出的候选和撤选权限。再次点选可撤回的卡即可撤选。尚未满足条件时右键优先撤回最近一张，允许完成时保留右键确认。

回归覆盖练习同调、味美喵奖品作为磷回之三弦猫的调整时撤回与换选、误选科技属 超图书馆员后改选废品增速者、同名素材下标重排、意外提示及服务器拒绝响应。相关用例见 `test_zzSynchroWithYummyTuners`、`practiceSynchroDraft`、`test_zReselectExtraMonster` 和 `synchroPreviewUsesNextRequestOnly`。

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
