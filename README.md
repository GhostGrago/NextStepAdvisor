<p align="center"><strong>English</strong> &nbsp; | &nbsp; <a href="README.zh-CN.md">简体中文</a></p>

<p align="center">
  <img src="docs/images/banner-en.svg" width="100%" alt="NextStepAdvisor — Leveling, raid logs and offline reports">
</p>

<p align="center">
  <strong>A leveling and raid companion for WoW Forever (China, client 1.60)</strong><br>
  Plan quests on an alt, check raid lockouts on your main, and review encounters offline.
</p>

<p align="center">
  <a href="https://github.com/GhostGrago/NextStepAdvisor/archive/refs/tags/v0.8.1.zip"><strong>Download v0.8.1</strong></a> &nbsp; · &nbsp;
  <a href="#character-modes">Character modes</a> &nbsp; · &nbsp;
  <a href="#quick-start">Quick start</a> &nbsp; · &nbsp;
  <a href="#report-preview">Report preview</a> &nbsp; · &nbsp;
  <a href="#commands">Commands</a> &nbsp; · &nbsp;
  <a href="https://github.com/GhostGrago/NextStepAdvisor/issues">Report an issue</a>
</p>

---

NextStepAdvisor (NSA) has two parts. The **in-game addon** tracks character progress and boss encounters. The **optional desktop tool** turns your local combat logs into an HTML report. Neither requires an account with a reporting service or a log upload.

> **Language and compatibility:** This guide is in English. The addon and reports currently use Simplified Chinese. The project targets the Chinese WoW Forever client, not Retail or other Classic versions.

## Character modes

![Automatic mode: leveling at levels 1–59 and endgame at level 60](docs/images/modes-en.png)

Settings are per character. With the optional leveling module installed, NSA loads it at levels **1–59**. Once you reach **60**, it stays unloaded after your next login or UI reload. Combat logging works in both modes.

- **Leveling:** Open `/nsa` for quest suggestions, gear advice and dungeon planning. Use `/nsa stats` for XP tracking. The navigation arrow and floating panel start hidden. Abandoning quests requires manual selection and confirmation.
- **Endgame:** Check lockouts with `/nsacd`. Use `/nsar stats` to review movement, resources and range samples from your last encounter.
- **Override:** Want to finish quests at level 60? Run `/nsa level on`, then `/reload`. Use `/nsa level auto` to restore automatic switching.

| In game · Lua | On your desktop · Python |
| --- | --- |
| Check saved raids, boss progress and reset times | Compare DPS, effective healing, damage taken, interrupts and dispels |
| Save gear, enchants, bag contents and profession cooldowns | Compare casts, talent points and gear at the pull |
| Sample movement, primary resource, target selection and range | Review failed casts, damage before death and changes between pulls |

The addon has profiles for all nine classes: Druid, Hunter, Mage, Paladin, Priest, Rogue, Shaman, Warlock and Warrior. All nine have passed simulated tests; not every class has been tested live.

## Quick start

### 1. Install the addon

[Download the v0.8.1 ZIP](https://github.com/GhostGrago/NextStepAdvisor/archive/refs/tags/v0.8.1.zip) and extract it. Exit the game. Open the extracted project folder and copy the two addon folders **side by side** into `_forever_\Interface\AddOns\`. Do not copy the enclosing project folder.

```text
_forever_/Interface/AddOns/
├── NextStepAdvisor/                    Required
│   └── NextStepAdvisor.toc
└── NextStepAdvisor_Leveling/           Optional
    └── NextStepAdvisor_Leveling.toc
```

Restart the game. Enable **NSA 角色助手** in the AddOns list. For leveling, make sure **NSA 练级扩展** is installed and enabled too. Type `/nsa info` to check the version and `/nsa level` to check the current mode.

If you only need raid lockouts, the main addon is enough. No Python installation is required. When upgrading, back up your addon folders and character settings, replace the addon folders, and keep your `WTF` directory.

### 2. Record a boss encounter

1. Enable **Advanced Combat Logging** in the game settings. Run `/nsar` to check the recording mode and log status.
2. The default is raids only. To include five-player dungeons, use `/nsar all` before entering.
3. After a boss fight, use `/nsar stats` to inspect the samples. Run `/reload` to save them to disk.

### 3. Open your first report

Keep the extracted `tools` folder in a writable location outside the game directory. Install [Python 3.10 or newer](https://www.python.org/downloads/). The report generator uses only the standard library.

- **Windows:** Double-click `tools\review.cmd` to generate and open `Review.html` in your browser.
- **Watch mode:** Double-click `tools\watch.cmd` to check for changes every minute. Refresh the open report to see updates. Close the terminal to stop watching.
- **Command line:** From the project root, run `python tools/review.py --open`.

<details>
<summary>Installed the game somewhere else?</summary>

The default Windows path is `C:\Program Files (x86)\World of Warcraft\_forever_`. In PowerShell, set `NSA_GAME_DIR` to the folder containing both `Logs` and `WTF`. Run these commands from the project root in the same window:

```powershell
$env:NSA_GAME_DIR = "D:\World of Warcraft\_forever_"
python tools/review.py --open
```

</details>

## Report preview

These screenshots show the Chinese interface with fictional characters and sample data.

### Compare the group

Read the columns from left to right: class, character, talents, DPS, effective healing, HPS, damage taken, interrupts, dispels and deaths. The report groups characters by class without assigning roles. Consider each player's responsibilities before comparing numbers.

![Nine-class report showing damage, healing, damage taken and utility](docs/images/team.png)

### Check a range issue

The Priest below has **180 samples**. Only **50** could be used to check Smite range, and **45** were in range. That gives **90%**, not 25%. Flash Heal uses a separate set of friendly targets. Missing readings do not count as out of range.

![Priest samples for movement, low resources, target selection, Smite and Flash Heal](docs/images/sample.png)

NSA checks two representative spells per class. It tests harmful spells against hostile targets and healing spells against friendly targets. Hunters also get a breakdown of Serpent Sting ticks and long gaps.

## Commands

| Command | Purpose |
| --- | --- |
| `/nsa info` · `/nsa level` | Show version and help · Show the current leveling mode |
| `/nsa level auto` · `/nsa level on` · `/nsa level off` | Choose automatic, always on or always off. Run `/reload` afterward. |
| `/nsa` · `/nsa stats` · `/nsa snapshot` | Open the leveling panel · Show XP stats · Capture quests and XP. Requires the leveling module. |
| `/nsa arrow` · `/nsa overlay` | Toggle the navigation arrow or floating panel while leveling |
| `/nsa save` | Capture gear and bags. Reload or log out to write the snapshot to disk. |
| `/nsa cd` | Check Salt Shaker and Transmute: Arcanite cooldowns |
| `/nsacd` | Check raid lockouts and reset times |
| `/nsar` | Show the recording mode, recording source and advanced logging status |
| `/nsar raid` · `/nsar all` | Record raids only (default) or include five-player dungeons |
| `/nsar off` | Stop NSA's automatic recording and sampling. Logging started by other tools is left alone. |
| `/nsar list` · `/nsar stats` | List recent encounters · Show the latest encounter samples |

## Troubleshooting

<details>
<summary>Why does /nsa only print help on my alt?</summary>

Check `/nsa level`. If the mode is off, run `/nsa level auto` and then `/reload`. Check that both addon folders are at the same level and the extension is enabled. Restart the client after installing a new addon folder.

</details>

<details>
<summary>Why do I see damage but no encounter samples?</summary>

Damage comes from the combat log. Samples come from the addon's character settings. Run `/reload` after the fight and regenerate the report. NSA matches the character, boss, start time and duration. It cannot reconstruct samples from before installation.

</details>

<details>
<summary>Why is the report empty or missing talents and gear?</summary>

The tool reads supported Forever v22 text logs under `Logs/WoWCombatLog*.txt`. Both the start and end of an encounter must appear in the same file. Without advanced logging, class, equipment and pet ownership data may be incomplete.

No third-party addon is required for basic reports. Optional local data from Polestar maps talent nodes, and ForeverLevelingBiS supplies Chinese item names. Without these mappings, some fields may be blank or display numeric IDs.

</details>

<details>
<summary>Why do the numbers differ from my in-game meter?</summary>

Rates use the full encounter duration. Damage excludes overkill and includes pets whose owners can be identified. Boss damage is matched by name, so check total damage on multi-target encounters. Effective healing excludes absorbs. Death recaps show up to five recorded hits in the preceding ten seconds. Repeated key presses can produce multiple failures without costing a full cast each time.

</details>

## Privacy and development

Reports stay on your computer. Redact player names, teammate details and local paths before sharing screenshots or filing issues. Keep raw logs, saved variables, caches and full reports out of public repositories.

[Main addon](NextStepAdvisor/) · [Leveling module](NextStepAdvisor_Leveling/) · [Report generator](tools/review.py) · [Tests](tests/) · [Data guide (Chinese)](AI_GUIDE.md) · [Changelog (Chinese)](CHANGELOG.md)

```bash
# Synthetic combat logs, standard library only
python -m unittest discover -s tests

# Optional Lua 5.1 simulations for all classes and both modes
python -m pip install lupa
python tests/check_lua.py
python tests/check_leveling.py
```
