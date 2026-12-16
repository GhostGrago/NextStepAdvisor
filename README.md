# NextStepAdvisor · 满级助手 0.8.0

面向《魔兽世界：无限》国服 1.60 的九职业满级插件和可选的本地复盘工具。游戏内记录装备、背包、专业冷却、团本进度和首领战现场状态，桌面端生成离线 HTML。

**升级注意**：从 0.7.0 升级后不再提供练级任务、路线导航、箭头或旧面板。仍需要它们可使用 [v0.7.0](https://github.com/GhostGrago/NextStepAdvisor/tree/v0.7.0)。备份原插件和角色存档，退出游戏后替换插件目录，不要删除 WTF。旧任务历史不主动清空。

## 安装与使用

1. 下载 [v0.8.0 源码 ZIP](https://github.com/GhostGrago/NextStepAdvisor/archive/refs/tags/v0.8.0.zip)，解压后仅复制内部的 NextStepAdvisor 文件夹到游戏版本目录下的 Interface/AddOns/。确认 NextStepAdvisor.toc 就在该文件夹内。重启客户端。
2. 开启游戏设置里的高级战斗日志。输入 `/nsa` 检查版本，`/nsar` 查看录制状态。默认在团本开始记录，不会主动关闭进入时已由其他工具开启的录制。
3. 打完首领后输入 `/nsar stats` 看最近一次采样，`/reload` 将存档写到本地。
4. 可选：保留 tools 文件夹在可写位置，安装 Python 3.10+。Windows 双击 review.cmd 或运行 `python tools/review.py --open`。watch.cmd 每分钟检查文件变化，已打开的报告需刷新。非默认路径请先设置环境变量 NSA_GAME_DIR 指向含 Logs 和 WTF 的游戏版本目录。例如 PowerShell：`$env:NSA_GAME_DIR="D:\World of Warcraft\_forever_"`。

| 指令 | 功能 |
| --- | --- |
| /nsa save | 采集装备和背包（重载或下线后落盘） |
| /nsa cd | 筛盐器、奥金转化冷却 |
| /nsacd | 团本进度和重置时间 |
| /nsar raid、/nsar all、/nsar off | 仅团本、含五人本、停止自动接管及采样 |
| /nsar list、/nsar stats | 最近战斗、现场样本 |

## 战斗数据怎么读

- 全职业：按职业查看 DPS、本体伤害、有效治疗、HPS、承伤、打断、驱散、死亡。个人对比优先同职业且三系点数相同的玩家，点数相同不代表天赋节点或职责相同。
- 每秒采样：移动、主资源低于 20%、是否选中目标、目标变更，以及职业对应的两个代表技能的射程。友方治疗技能只统计友方目标。无法读取时显示未知。技能范围不是精确码数；低怒气或低能量不代表失误。
- 猎人的钉刺、射击对比为附加项目。治疗统计不含吸收盾，死亡回看不是完整死亡归因。记录失败尝试不等于丢失施法次数。
- 无第三方插件也可看基础报告。Polestar 本地数据可选，用来还原天赋；ForeverLevelingBiS 可选，用来显示中文物品名称。仅支持可识别的 Forever v22 文本日志；只纳入同一文件内完整的首领战。
- 数据保留在本机。不要公开上传角色存档、日志、缓存或含队友名字的战报。详情见 [数据说明](AI_GUIDE.md)。

## 开发验证

`python -m unittest discover -s tests` 使用合成日志。另安装 lupa 可执行 `python tests/check_lua.py` 测试九职业 Lua 事件。模拟结果不等于九职业实机验证。
