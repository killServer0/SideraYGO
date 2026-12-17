# 持续影子决斗实验

这是独立的 Windows 离线对照工具。联机客户端的 `--shadow-duel` 默认使用持续版并处理同环公开信息。实验不连接房间，不修改玩家配置或原始录像。

## 数据隔离

1. `capture.exe` 独占完整录像和录像回应。它调用仓库内的 `SingleDuel::Analyze`，按真实房间规则拆出两路消息，从 `PROCESSOR_DRAW` 的效果处理器读取对照卡号。
2. Python 分别将同一位玩家的消息按顺序交给三个独立进程。每次请求只有一个视角的消息，不含录像路径、种子、另一方回复、真实来源或未来牌表。进程复用卡库，每次请求新建对局对象。消息按顺序消费，推算使用触发时或抽卡前的场面。
3. 每路 `predict.exe` 使用 `DuelState` 和 `DuelJournal`。不启用手牌推测，检查对手抽卡消息中是否混入非公开卡号。未知位置由 `TEMP_CARD_ID` 占位。直接连锁和经核对的公开提示共用现有归属逻辑，只有需要试算的抽卡会由不同策略给出来源。
4. 对照端检查每条抽卡的玩家、顺序和张数，随后比较来源。正式、超先行和历史录像脚本只在回放端按需切换，预测端始终使用同一套当前客户端资源。不要给预测端提供带有本地录像来源扩展的消息。

## 三种模式

- `baseline` 复用原有的 `SnapshotProbe`，场面变化或试算后重新建场。
- `continuous` 从开局保留一个核心，按消息更新客户端场面。在回合、阶段、召唤成功、伤害、回复和连锁环结算等节点同步。未变化的场上实例保留 Lua 状态，变化的槽位按当前可见信息替换，牌堆从最早变化的槽位开始更新。增量注册本回合新生效的抽卡效果。结算过程中发生的事件在该环结束后统一处理。
- `ondemand` 使用同一个快照实现，仅在实际需要试算的抽卡到达时建场。用于估计省去后台同步的计算成本。

持续版会先在触发事件上运行脚本，在实际抽卡到达后检查该组是否仍适用。事件、抽卡方或张数与候选不符时，可从抽卡前可见场面重建，并按现有策略尝试不同的特召方。候选要通过整组校验才进入对局记录。额外的抽卡会撤销不匹配的归属。装备、素材或对象关系无法单独更新、处理器中断等情况也会放弃该核心。恢复点只有公开快照，不含丢失的 Lua 私有变量。

这里的持续运行是按可见事件推进核心。它仍依赖客户端识别事件、形成待核对的抽卡组，不执行对手未公开的选择或自动代答。两种策略可能同时漏掉未进入试算的事件。它也不会独立验证整局的所有操作是否合法。

## 复现

先按[开发文档](../../docs/development.md)通过 `tools/windows/dev.ps1` 完成主工程 Release 构建。实验目标利用其中现有的核心、Lua、LZMA、libevent 静态库，不加入客户端安装包。以下命令在仓库根目录运行，`$sample` 指向本地测试用的 YRP 目录或已固定的样本清单。

```powershell
$qt = ((Get-Content build/sidera-main/CMakeCache.txt | Select-String '^CMAKE_PREFIX_PATH').ToString().Split('=')[-1])
$env:PATH = "$qt/bin;$env:PATH"
$env:QT_QPA_PLATFORM = 'offscreen'
$env:QT_QUICK_BACKEND = 'software'
$lab = 'build/shadow-lab'
$resources = 'build/sideraygo-portable/resources'
cmake -S tools/shadow_duel -B $lab -G "Visual Studio 17 2022" -A x64 "-DCMAKE_PREFIX_PATH=$qt"
cmake --build $lab --config Release --parallel 4
python -B tools/shadow_duel/check.py --bin "$lab/Release" --resources $resources
python -B tools/shadow_duel/compare.py --bin "$lab/Release" --resources $resources --sample $sample --output "$lab/run.jsonl" --jobs 4
python -B -X utf8 tools/shadow_duel/report.py "$lab/run.jsonl"
```

- 资源目录须包含现有的 `active.json`、版本资源、超先行包和历史脚本。工具只读这些文件。自定义主工程目录时设置 CMake 的 `-Dsdk=...`。
- 清单为 JSON 数组，每项含 `hash` 和 `anonymous`，分别为原录像和去名副本的 SHA-256。副本相对清单存放在 `anonymous/<hash>.yrp`。使用清单时也可给报告脚本加 `--sample` 检查结果是否完整。局部验证用 `--limit`，另选结果文件名。对比脚本不会覆盖已有结果。
- `check.py` 通过临时扩展脚本验证第一次受伤不抽、第二次才抽的跨事件状态，以及重复抽卡、视角和局间隔离。临时目录在完成后自动清理。
- 结果 JSONL 只存计分数据和耗时，不存消息流。报告输出同名 Markdown 和差异 CSV。两个视角按两条判定统计。分母只含同一局的三个模式均成功对齐的记录。须同时查看未对齐和超时数，不能只比较命中率。
- 同步节点在前两组固定一致。实际客户端会合并刷新，离线计时也不含网络、界面、管道排队及超时等待。不能直接把离线耗时当成实战延迟。

## 同环公开信息复测

默认对照保留首次实验的三种算法。用 `--disclosures` 复测客户端默认策略。`ShadowFeed` 和 `Continuous::request` 与客户端共用，工具同步调用，不涉及客户端定时刷新、进程管道、断线和积压处理。持续版跟踪同一环内已经特召的实例。随后收到 `MSG_CONFIRM_CARDS` 时，只给对应实体先前未知的特召事件补充卡号。其他卡占用相同区域不会继承，展示层和玩家手牌保持不变。

```powershell
python -B tools/shadow_duel/compare.py --bin "$lab/Release" --resources $resources --sample $sample --output "$lab/disclosures.jsonl" --disclosures
python -B -X utf8 tools/shadow_duel/report.py "$lab/run.jsonl" --retest "$lab/disclosures.jsonl"
```

本项对照复测前后的回合、抽卡方、张数和真实来源序列。回放失败或序列不同会单独列为未对齐。复测结果与首次测试分开报告。
