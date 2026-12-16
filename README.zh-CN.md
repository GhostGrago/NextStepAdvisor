<p align="center"><a href="README.md">English</a> &nbsp; | &nbsp; <strong>简体中文</strong></p>

<p align="center">
  <img src="docs/images/banner.svg" width="100%" alt="NextStepAdvisor 双模式角色助手 · 小号练级 · 满级复盘">
</p>

<p align="center">
  <strong>《魔兽世界：无限》国服的角色助手与离线战斗报告</strong><br>
  小号看任务与升级建议，满级查团本进度。打完首领，再用本地战报复盘。
</p>

<p align="center">
  <a href="https://github.com/GhostGrago/NextStepAdvisor/archive/refs/tags/v0.8.1.zip"><strong>下载 v0.8.1</strong></a>　·　
  <a href="#双模式">双模式</a> ·
  <a href="#快速开始">快速开始</a>　·　
  <a href="#战报预览">战报预览</a>　·　
  <a href="CHANGELOG.md">更新记录</a>　·　
  <a href="https://github.com/GhostGrago/NextStepAdvisor/issues">反馈问题</a>
</p>

---

## 双模式

![自动模式：1–59 级加载练级扩展，60 级仅加载主插件；每个角色可独立切换](docs/images/modes.png)

**同一套插件，每个角色单独设置。** 安装练级扩展后，小号默认开启任务和副本建议。达到 60 级后，下次重载或登录就会切回精简模式。两个模式都能记录战斗，不需要为了切换角色反复安装。

- **练小号**：输入 `/nsa` 打开建议面板，`/nsa stats` 查看经验统计。导航箭头和悬浮窗默认关闭，任务整理需手动确认。
- **打团本**：输入 `/nsacd` 查进度，`/nsar stats` 看最近一场首领战的移动、资源和射程。
- **按需选择**：输入 `/nsa level` 查看当前模式。满级还想清任务？用 `/nsa level on`，再输入 `/reload`。不影响其他角色。

| 游戏内 · Lua 插件 | 桌面端 · Python 报告 |
| --- | --- |
| 查询已锁定的团本、首领进度与重置时间 | 看全团 DPS、有效治疗、承伤、打断、驱散 |
| 保存装备、附魔、背包及专业冷却 | 对照同职业技能次数、天赋点数和开战装备 |
| 首领战中采样移动、主资源、目标和射程 | 回看施法失败原因、死亡前伤害和历次表现 |

支持国服 **1.60** 的战士、圣骑士、猎人、潜行者、牧师、萨满祭司、法师、术士和德鲁伊。九职业已通过模拟测试，尚未逐职业完成游戏内验证。

## 快速开始

### 1 · 安装游戏插件

下载 [v0.8.1 压缩包](https://github.com/GhostGrago/NextStepAdvisor/archive/refs/tags/v0.8.1.zip) 并解压。退出游戏，在解压后的项目目录里找到下面两个文件夹，**并排**复制到 `_forever_\Interface\AddOns\`，不要把整个 ZIP 外层目录放进去。

```text
_forever_/Interface/AddOns/
├── NextStepAdvisor/                    主插件，必装
│   └── NextStepAdvisor.toc
└── NextStepAdvisor_Leveling/           练级扩展，可选
    └── NextStepAdvisor_Leveling.toc
```

重启客户端，在插件列表启用 **NSA 角色助手**。需要练小号时，确认 **NSA 练级扩展** 也已安装且未被禁用。输入 `/nsa info` 查看版本，输入 `/nsa level` 查看当前角色的加载状态。

> 只想查团本进度？只装主插件即可，无需 Python。升级时先备份旧插件和角色存档，替换插件目录并保留 WTF。桌面战报工具在压缩包的 `tools` 里，单独放在游戏目录外即可。

### 2 · 记录一场首领战

1. 在游戏设置中启用**高级战斗日志**。输入 `/nsar` 检查模式和日志状态。
2. 默认只在团本录制。想在五人本试用，进本前输入 `/nsar all`。
3. 打完首领输入 `/nsar stats` 查看现场采样，再输入 `/reload` 把角色存档写到本机。

### 3 · 打开第一份战报

保留解压出来的 `tools` 文件夹，放在有写入权限的位置。安装 [Python 3.10 或更新版本](https://www.python.org/downloads/)，无需额外 Python 包。

- **Windows**：双击 `tools\review.cmd`，浏览器会打开本地的 `Review.html`。
- **持续更新**：双击 `tools\watch.cmd`，每分钟检查一次文件变化。报告更新后刷新浏览器，关闭命令窗口即可停止。
- **命令行**：在解压后的项目根目录执行 `python tools/review.py --open`。

<details>
<summary>游戏不在默认路径？展开查看如何指定目录</summary>

默认目录为 `C:\Program Files (x86)\World of Warcraft\_forever_`。在项目根目录打开 PowerShell，把下面的路径换成**同时包含 Logs 和 WTF 的目录**，然后在同一窗口运行：

```powershell
$env:NSA_GAME_DIR = "D:\World of Warcraft\_forever_"
python tools/review.py --open
```

</details>

## 战报预览

以下截图来自 v0.8.1 报告工具，角色名和数字均为模拟数据。

### 全团对照：按职责看表现

输出看本体伤害和技能次数，治疗看有效治疗与驱散，坦克结合承伤和死亡记录看关键阶段。报告按职业分组，不会自动判定职责。

![九职业报告示例：天赋、DPS、有效治疗、HPS、承伤、打断、驱散和死亡](docs/images/team.png)

### 个人复盘：从一次射程问题查起

下图的牧师在 180 次现场采样中，有 50 次能判断敌方目标是否在惩击射程内，其中 45 次在范围内，覆盖率为 **90%**。快速治疗单独统计友方目标，不能把切换目标的时间算成超距。

![牧师现场采样：移动、主资源、目标选择，以及惩击和快速治疗的不同有效样本](docs/images/sample.png)

每个职业选取两个代表技能。治疗技能只检查友方目标，攻击技能只检查敌方目标。猎人另有毒蛇钉刺跳数和长间隔对照。

## 游戏指令

| 指令 | 用途 |
| --- | --- |
| `/nsa info` · `/nsa level` | 查看版本和帮助 · 查看练级模式 |
| `/nsa level auto` · `on` · `off` | 自动 · 强制加载 · 不加载；切换后输入 `/reload` |
| `/nsa` · `/nsa stats` · `/nsa snapshot` | 练级面板 · 经验统计 · 采集任务和经验（需加载扩展） |
| `/nsa arrow` · `/nsa overlay` | 切换箭头和悬浮窗（需加载扩展） |
| `/nsa save` | 更新装备、背包快照；重载或下线后写入本地 |
| `/nsa cd` | 查询筛盐器、奥金转化的专业冷却 |
| `/nsacd` | 查询团本锁定和重置时间 |
| `/nsar` | 查看录制来源、模式和高级日志状态 |
| `/nsar raid` · `/nsar all` | 仅团本（默认）· 包含五人本 |
| `/nsar off` | 停止 NSA 自动录制及采样，不接管其他工具开启的录制 |
| `/nsar list` · `/nsar stats` | 最近战斗记录 · 最近一次现场采样 |

## 常见问题

<details>
<summary>为什么小号输入 /nsa 只看到文字帮助？</summary>

先用 `/nsa level` 检查模式。如果是关闭状态，输入 `/nsa level auto` 后重载。若仍未加载，请检查两个插件目录是否平级、扩展是否启用。首次添加新插件目录后要重启客户端，单独重载不一定能识别。

</details>

<details>
<summary>为什么有伤害数据，却没有现场采样？</summary>

伤害来自游戏的战斗日志，现场采样来自 NSA 角色存档。战斗结束后先 `/reload`，再重新生成报告。只有角色、首领、开战时间和时长匹配才会关联。安装前的战斗无法补采。

</details>

<details>
<summary>为什么没有战报，或者缺少天赋和装备？</summary>

工具读取 `Logs/WoWCombatLog*.txt` 中可识别的 Forever v22 日志。一次首领战的开始和结束必须在同一文件。高级日志关闭时，职业、装备和宠物归属可能不完整。

基础报告不要求第三方插件。可选的 Polestar 提供天赋节点映射，ForeverLevelingBiS 提供物品中文名；缺少映射时，部分数据只显示编号或留空。

</details>

<details>
<summary>为什么和游戏内伤害统计不同？</summary>

报告按整场战斗时长计算速率，扣除过量伤害并合并可识别的宠物。首领本体按名称匹配，多目标或异名战斗请结合总伤查看。有效治疗不含吸收盾；死亡回看取死前 10 秒内最后 5 次已记录伤害。重复按键也会产生失败记录，不能直接当成损失的施法次数。

</details>

## 数据与开发

**数据留在本机。** 分享报告或提交问题前，请先隐去角色名、队友信息和本地路径。不要把原始日志、WTF 存档、缓存或完整战报发到公开仓库。

[数据字段与匹配规则](AI_GUIDE.md) · [主插件](NextStepAdvisor/) · [练级扩展](NextStepAdvisor_Leveling/) · [报告工具](tools/review.py) · [测试用例](tests/)

```bash
# 合成战斗日志测试，仅需 Python 标准库
python -m unittest discover -s tests

# 可选：安装 Lua 运行环境并运行九职业模拟
python -m pip install lupa
python tests/check_lua.py
python tests/check_leveling.py
```
