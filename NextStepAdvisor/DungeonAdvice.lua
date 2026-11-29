-- Data only: Claude's offline per-dungeon quest plans (which quests are worth taking).
-- Edited by Claude; shown in chat by DungeonPlan.lua. /reload picks up changes.
-- tier: must=一定要做, side=值得顺便接, maybe=看情况, no=做不了/不做
local _,ns=...
ns.DungeonAdvice={
 updated="11-23 50级（补 Polestar 数据）",
 dungeons={
  {key="zf",name="祖尔法拉克",aliases={"zf","祖尔法拉克","zulfarrak"},instanceID=209,status="done",maxLevel=54,
   summary="一趟约 3–4 万任务经验 + 石工兄弟会之戒；能召唤加兹瑞拉再 +1.4 万",
   before="进本前在加基森接《巨魔调和剂》；路过雷霆崖就去莫高雷接《祖穆拉恩的头颅》；问队友有没有祖尔法拉克之槌",
   quests={
    {id=2768,name="探水棒",tier="must",xp=12600,
     how="救出布莱中士小队：先跟地精维格利对话，再跟布莱中士对话（顺序反了整趟白打），打完从布莱身上拿探水棒",
     turnin="加基森·沙克斯·比格维兹（奖励石工兄弟会之戒 +14 敏）"},
    {id=3527,name="摩沙鲁的预言",tier="must",xp=10500,
     how="殉教者塞卡掉第一块石板，水占师维蕾萨掉第二块",turnin="热砂港·叶基亚，交完接《远古之卵》"},
    {id=2865,name="圣甲虫的壳",tier="must",xp=7800,
     how="进本靠左圣甲虫大厅，甲虫不主动攻击，捡 5 个壳",turnin="加基森·特兰雷克"},
    {id=2846,name="深渊皇冠",tier="must",
     how="水占师维蕾萨掉（和第二块石板一起）",turnin="尘泥沼泽·塔贝萨（要专门跑一趟）"},
    {id=4787,name="远古之卵",tier="side",xp=5900,
     how="交《摩沙鲁的预言》后接，和沉没的神庙有关",turnin="热砂港·叶基亚"},
    {id=3042,name="巨魔调和剂",tier="side",xp=7800,
     how="加基森·特伦顿·轻锤接，无前置；本里所有巨魔都掉，凑 20 个，凑不满就放弃别多刷",turnin="加基森·特伦顿·轻锤"},
    {id=96775,name="祖穆拉恩的头颅（Zum'rah's Head）",tier="maybe",xp=10100,
     how="无限服新任务，部落专属：要先去莫高雷 32.5,20.6 找马祖孔接（进本前接，打完再交）；本里杀巫医祖穆拉恩拿头。路过雷霆崖就接，别专门跑",
     turnin="莫高雷·马祖孔"},
    {id=2770,name="加兹瑞拉",tier="maybe",xp=14200,
     how="要用祖尔法拉克之槌敲锣召唤（你跳过辛特兰，自己没有）；队友有槌就让他共享任务，奖励棍子上的胡萝卜",
     turnin="闪光平原·维兹尔·铜栓"},
    {id=10,name="谢申克的救赎",tier="maybe",
     how="要先去塔纳利斯南边虫巢拿设备（蝎子会叫帮手），后面还有昆虫研究任务链；想省时间就放弃",turnin="加基森·菲兹杜瑟"},
    {id=625,name="科泰罗的谜题",tier="maybe",
     how="已完成，但要去尘泥沼泽山洞交；去尘泥沼泽交深渊皇冠时顺路，否则放弃",turnin="尘泥沼泽山洞"},
    {id=2936,name="蜘蛛之神",tier="no",xp=9700,how="前置在辛特兰，你跳过了，接不到"},
   }},
 },
}
