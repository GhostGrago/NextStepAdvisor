# 0.8.1 · 复盘数据说明

读取前先核对角色、快照时间和采样来源。不要执行存档中的 Lua。离线工具只提取指定格式的采样行，不执行游戏代码。

- 角色数据：WTF/Account/<账号>/<服务器>/<角色>/SavedVariables/NextStepAdvisor.lua。analysisSnapshot.schemaVersion=3；sections 内 fresh 表示最新采样，retained 表示上次样本，unavailable 表示缺失。
- raidLog 记录服务器已锁定的进度；observedEncounters 是观察到的战斗结束事件。combatReview.history 最多 150 条，probe 是抽样计数，sampleLine 是与战斗日志匹配的摘要。NSA80 含职业标识，并兼容旧版 NSA77 猎人样本。
- 匹配检查：角色 GUID、首领 ID、开战时间相差不超过 8 秒、时长相差不超过 10 秒。不匹配不关联。不用历史战斗倒推现场状态。
- Logs/WoWCombatLog*.txt 为原生战斗事件。报告按完整战斗时长计算速率；合并可识别宠物；本体依靠名称匹配。多目标或异名首领要结合总伤判断。现场样本是整场汇总，不足以证明某次技能断档由走位或资源导致。
- 对比同职业时考虑死亡、任务分工、阶段与目标。有效治疗不含吸收盾，不以 DPS 单独评判坦克和治疗。未启用高级日志时可能缺天赋、职业或装备。

- 练级模块按角色加载。levelMode 未设置时为 auto；任务和经验在 leveling.analysisSnapshot，和主插件的 analysisSnapshot 分开保存。不加载扩展时旧任务快照不会刷新，请检查 capturedAt。
