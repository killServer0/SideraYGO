# 音效试听室选材

## 第三轮

第三轮沿用下表中 Vrymaa、Kenney 和 rubberduck 的 CC0 音源。具体选段、滤波、变速、音量和叠放位置见 [duel_cues.py](duel_cues.py)。没有从官方游戏或动画截取音轨。两组都使用自行制作的短音来表现系统提示、LP 计数和调谐。

- 用短发牌、滑动和接触声提示动作。召唤另加登场声，同调逐级升高，超量分层扣合，连接逐点接通。
- 连锁成立与处理分别用扣合与释放，发动偏亮，无效收向低频。模拟片段演示 C2 无效 C1。
- LP 片段按支付 800、受伤 2000、恢复 1000 排列。扣除和恢复的音高方向相反，支付省去受伤的冲击。两套新音效在约 390 毫秒时发出计数结束音。

## 第二轮

B、C 各九条，逐项使用独立片段。以下五个来源的发布页均标注 [CC0](https://creativecommons.org/publicdomain/zero/1.0/deed.zh-hans)。这份许可不涉及 A 组经典素材。

| 作者与发布页 | 本轮采用的内容 |
| --- | --- |
| Vrymaa · [Shuffling deck & deal](https://freesound.org/people/Vrymaa/sounds/734631/) | B 洗牌、抽卡、盖卡、翻卡。选取洗牌和发牌录音中的不同动作片段。 |
| Hano_van_Dalen · [Cards Handling](https://freesound.org/people/Hano_van_Dalen/sounds/767311/) | B 通常召唤。作者使用 Zoom H6 录制纸牌洗牌和翻动。 |
| Kenney · [Casino Audio](https://opengameart.org/content/54-casino-sound-effects-cards-dice-chips) | C 前五项。用展开、滑牌和落牌拟音表现不同动作。 |
| Kenney · [Interface Sounds](https://opengameart.org/content/interface-sounds) | B 效果发动，两组的发动询问和无效。选取玻璃声、提问和错误提示音。 |
| rubberduck · [80 CC0 RPG SFX](https://opengameart.org/content/80-cc0-rpg-sfx) | C 效果发动和两组特殊召唤。选用施法、火焰音效。 |

前两项使用作者页面提供的高质量 MP3 试听音源，未使用原始 WAV。两位作者都没有说明使用游戏王卡套或桌垫。其余游戏音效未逐条注明制作方法，可能包含电子音色。

具体下载地址、SHA-256、压缩包内成员名和剪辑毫秒数在 [samples.py](samples.py)。剪辑保留原始速度和音高，对纸牌声做频段整理，边缘短淡入淡出，各动作单独平衡试听音量。没有混入第一轮合成样音。
