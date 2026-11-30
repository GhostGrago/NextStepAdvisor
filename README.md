# NextStepAdvisor（下一步建议）

魔兽世界：无限服（1.60 客户端）全职业 1–60 练级助手插件（0.7.0 起不再只限猎人）。只读游戏信息，不自动操作。
它把角色的等级、任务、装备、背包、专业冷却记到本地存档，方便桌面 AI 读取后给出升级路线、任务取舍和装备建议。

## 安装
1. 点右边 **Releases** 下载最新的 `NextStepAdvisor_x.y.z.zip`（或者点绿色 **Code → Download ZIP**）。
2. 解压，把 `NextStepAdvisor` 文件夹整个放进：
   `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\`
   放好后应是 `...\AddOns\NextStepAdvisor\NextStepAdvisor.toc`（别多套一层文件夹）。
3. 角色选择界面左下「插件」里确认勾上「下一步建议」，必要时勾「加载过期插件」。
4. 进游戏输入 `/nsa` 能打开窗口就装好了。

## 把数据交给 AI
插件只在**下线或 /reload** 时把数据写进本地文件：
1. 正常玩一会儿，然后 `/reload` 或下线。
2. 文件位置：
   `C:\Program Files (x86)\World of Warcraft\_forever_\WTF\Account\<账号文件夹>\<服务器编号>\<角色名>\SavedVariables\NextStepAdvisor.lua`
3. 让能读本地文件的 AI（比如 Claude Code 桌面版）读这个文件；或者把文件发给朋友分析。
   文件里只有游戏数据，没有账号密码。

插件原理和给 AI 的说明见 [AI_GUIDE.md](AI_GUIDE.md)。

## 更新
有新版本时重新下载，把 `AddOns\NextStepAdvisor` 整个文件夹替换掉即可（存档在 WTF 里，不会丢）。
