-- Passive presentation only: never alters candidates, scores or adapter data.
local _,ns=...
local UI={own={}}; ns.UI=UI
local frame,scroll,rows
local lines,expanded={},{}
local rendered={}
local collapsed={settings={},help={commands=true}} -- session-only fold state
local ROW_H,NROWS,W,H=22,18,620,530
local ARROW_MARK="|TInterface\\Minimap\\MinimapArrow:12:12|t"
local labels={done="已完成",failed="失败",otherClass="非猎人，已排除",faction="阵营不符",levelLow="等级未到",
 prereq="前置未完成",exclusive="互斥任务",unverified="资格未核实",missing="数据未收录/疑似差异",hidden="RXP 隐藏或显示条件未知",
 notAccepted="未接取",statusUnknown="日志完成/失败状态未知",gray="经验大减（约）",urgent="即将/已经掉经验",xpUnknown="经验未知",
 rxpSkipped="RXP 跳过",abandoned="最后记录为放弃",missed="路线漏做",
 forgotten="[漏] 漏交：当前指南的交付/完成步骤已经过或跳过",plannedAhead="[后] 规划稍后交：RXP 将在后续绕行后交付，当前不催交",
 aheadOfRoute="实际等级领先路线计划",earlyDo="[早] 可提前：等级已超过该步骤计划等级",
 timingUnknown="RXP 时序未知，不推断漏交",nearby="交付 NPC 在附近",
 decayBeforeTurnin="[衰] 等到规划交付时会掉经验（按领先等级预测，近似）",
 legacy="[遗] 遗留可交：当前 RXP 指南没有它的步骤（上一本指南留下）",
 onRoute="[顺] 顺路：交付 NPC 在接下来几步的区域",hostileCapital="[敌] 敌对主城：灰显，不进前三、不提醒"}
-- Tooltip hygiene: only hide GameTooltip when one of our own widgets owns it.
function UI.RegisterOwn(f) if f then UI.own[f]=true end end
function UI.HideOwnTooltip()
 local owner=GameTooltip and GameTooltip.GetOwner and GameTooltip:GetOwner()
 if owner and UI.own[owner] then GameTooltip:Hide(); return true end
 return false
end
-- Short coloured badges (name column is ~205px).
function UI.Badge(c)
 local f=c.flags or {}
 local b
 if c.hostile then b="|cff999999[敌]|r"
 elseif f.forgotten then b="|cffff3333[漏]|r"
 elseif f.urgent or f.gray or f.decayBeforeTurnin then b="|cffff9933[衰]|r"
 elseif c.urgentTurnin then b="|cffff9933[急]|r"
 elseif c.legacyTurnin then b="|cffffd100[遗]|r"
 elseif f.plannedAhead then b="|cff999999[后]|r"
 elseif f.earlyDo then b="|cff33ff33[早]|r" end
 if f.onRoute and not f.forgotten then b=(b or "").."|cff66ccff[顺]|r" end
 -- 0.6.2: RXP says accept, but it cannot be accepted now (short tag only).
 local block=c.acceptBlock
 if block and block.kind~="unverified" then b="|cffff5555["..tostring(block.tag).."]|r"..(b or "") end
 return b and b.." " or ""
end
local function add(text,data,kind,color)
 if (kind=="detail" or kind=="action" or kind=="link") and not data then data={text=text} end
 lines[#lines+1]={text=text,data=data,kind=kind,color=color}
end
local function flagText(c)
 local out={}
 for k,v in pairs(c.flags or {}) do if v then out[#out+1]=labels[k] or k end end
 table.sort(out); return table.concat(out,"；")
end
local function number(v) return v and ("%.0f"):format(v) or "未知" end
local function xpText(c)
 if c.score~=c.rawXP then return "有效/原始 "..number(c.score).."/"..number(c.rawXP) end
 return number(c.score).."经验"
end
local function distanceText(c,short)
 if c.distance then
  if short and c.distance>=10000 then return ("约%.1f万码"):format(c.distance/10000) end
  return "约"..number(c.distance).."码"
 end
 if short and c.distanceStatus=="跨大陆/跨地图" then return "跨大陆" end
 return c.distanceStatus or "距离未知"
end
local function identity(c) return c.key or (c.questId and "q:"..c.questId) or tostring(c) end
local function gearText(c)
 -- No GearInsight => no estimate line at all.
 if not ns.Gear:Available() then return nil end
 local value=c.kind=="dungeon" and c.sumDelta or c.gearEstimate
 local pending=c.kind=="dungeon" and (c.pending or 0)>0 or c.gearPending
 local text
 if (value or 0)>0 then text=("装备估算 +%.1f（GearInsight，只展示，不计分）"):format(value) end
 if pending then text=(text and text.."；" or "").."装备待缓存" end
 return text
end
local function details(c)
 local out={}
 local function put(text,item) out[#out+1]={text=text,item=item} end
 local block=c.acceptBlock
 if block then put("RXP 纠正："..tostring(block.tag).."；"..tostring(block.detail)) end
 put(xpText(c)..(c.xpApprox and "（约）" or "")..((c.unknownXP or 0)>0 and "；另有 "..c.unknownXP.." 项经验未知" or ""))
 local adv=c.questId and ns.Abandon.byID and ns.Abandon.byID[c.questId]
 if adv and ns.Quests:InLog(c.questId) then put("放弃建议："..adv.tier.."；"..adv.reason) end
 put((c.groupRequired and (c.stage=="turnin" and "精英/组队；当前仅交付，不扣组队分" or "精英/组队；组队系数扣减 "..number(ns.db.groupPenalty*100).."%") or "单人").."；"..distanceText(c))
 if c.rxp then put("RXP 第 "..tostring(c.routeIndex or "?").." 步") end
 if c.timing then
  local t=c.timing
  put("RXP 接取/完成/交付："..tostring(t.acceptIndex or "?").." / "..tostring(t.completeIndex or "?").." / "..tostring(t.turninIndex or "?")..
    "；当前 "..tostring(t.currentStep or "?").."；交付步差 "..tostring(c.turninDelta or "未知"))
 end
 if c.plannedLevel then put("实际等级 "..ns.Compat.Level().." / 步骤计划等级 "..c.plannedLevel.."（非任务经验）") end
 if c.projectedLevel and c.level then put("预测规划交付时等级 "..c.projectedLevel.."；任务等级 "..c.level.."（≥+5 掉经验）") end
 if c.location then
  local p=c.location
  if p.npc then put("交付 NPC："..tostring(p.npc)) end
  put("位置："..tostring(c.zone or p.zone or "世界坐标").." / 地图 "..tostring(p.map or p.instance or "未知")..(p.x and p.y and ("（%.1f, %.1f）"):format(p.x,p.y) or ""))
 end
 local gear=gearText(c); if gear then put(gear) end
 local flags=flagText(c); if flags~="" then put(flags) end
 if c.kind=="dungeon" and c.d then
  local d=c.d; local src=d.src or {}
  if c.hostile then put("敌对主城副本：仅列出，不进前三、不提醒、不占副本名额") end
  put("等级 "..tostring(d.lo or "?").."–"..tostring(d.hi or "?").."；不估怪物经验/耗时；/fdr 查看路线")
  if d.shared then put("各翼共享整个副本任务池，非单翼完成承诺") end
  if d.side and d.side~="" then put("区域阵营："..d.side.."；任务阵营另行过滤") end
  put("来源：等级 "..(src.range or "无").."；任务 "..(src.quests or "无").."；掉落 "..(src.loot or "无").."；入口 "..(src.entrance or "无"))
  if #(d.conflicts or {})>0 then put("等级来源冲突：已按 DF > GI > FDR > 兜底处理") end
  for _,u in ipairs(c.upgrades or {}) do
   if (u.delta or 0)>0 then
    local name=ns.Compat.GetItemInfo(u.id) or ns.AdapterXR:ItemName(u.id) or ("物品 "..u.id)
    put(tostring(u.label or u.slot).." · "..name..(" +%.1f × %.1f%% = %.1f"):format(u.delta,(u.p or 0)*100,u.contribution or 0)..(u.approx and "（均分估算）" or ""),u.id)
   end
  end
  for _,q in ipairs(c.questDetails or {}) do
   local why=flagText(q)
   put("任务 "..q.id.." · "..q.title.." · "..(q.eligible==true and "可计入" or (q.eligible==false and "受阻/已完成" or "资格未知")).." · "..number(q.xp).."经验"..(why~="" and "；"..why or ""))
  end
 end
 return out
end
local function action(c,rank)
 local unique=c.questId and "q:"..c.questId or identity(c)
 if rendered[unique] then return end;rendered[unique]=true
 local key=identity(c); local info=details(c)
 local flags=c.flags or {}
 local warning=flags.forgotten or flags.urgent or flags.gray or flags.decayBeforeTurnin
 local isTarget=ns.Arrow and ns.Arrow.currentKey~=nil and ns.Arrow.currentKey==c.key
 local name=(rank and rank..". " or "")..UI.Badge(c)..tostring(c.title or "未命名动作")
 local fields={name=(expanded[key] and "- " or "+ ")..name,xp=c.hostile and "敌对主城" or number(c.score).."经验",
  group=c.groupRequired and "组队" or "单人",distance=distanceText(c,true),
  warning=(warning and "!" or "")..(isTarget and ARROW_MARK or "")}
 local tip={name}
 for i,d in ipairs(info) do if i<=10 then tip[#tip+1]=d.text end end
 if #info>10 then tip[#tip+1]="更多明细请左键展开" end
 tip[#tip+1]="|cff999999左键：展开/收起；右键或 Shift+左键：设为箭头目标|r"
 local color=c.hostile and "|cff999999" or nil
 add(table.concat({fields.name,fields.xp,fields.group,fields.distance,fields.warning},"    "),{row=key,candidate=c,text=table.concat(tip,"\n"),fields=fields,warning=warning},"action",color)
 if expanded[key] then
  for _,d in ipairs(info) do add("    "..d.text,{text=d.text,item=d.item},"detail") end
  if c.kind=="dungeon" then
   local zone=ns.Routes:DungeonZone(c)
   add("    [路线] 前往 "..tostring(zone or c.title),{routeTo=c,text="切换到路线页并填入目的地"},"link")
  end
 end
end
local function section(key,title,count,body)
 local open=ns.db.sections[key]
 add((open and "- " or "+ ")..title.." · "..count,{section=key,text=title.." · "..count.."\n点击"..(open and "收起" or "展开")},"section")
 if open then body() end
end
local function bundleLines(b)
 local open=expanded[b.key]
 add((open and "- " or "+ ")..b.title,{row=b.key,bundle=b,text=b.title},"bundle")
 if open then
  for _,c in ipairs(b.members) do
   add("    "..(c.stage=="turnin" and "交：" or "做：")..c.title,{row=c.key,candidate=c,text=c.title},"detail")
  end
 end
end
local tabs={{'advice','建议','INV_Misc_Note_01'},{'quests','任务','INV_Misc_Book_09'},
 {'dungeons','副本','INV_Misc_Bag_10'},{'routes','路线','Ability_Hunter_Pathfinding'},
 {'abandon','放弃','INV_Misc_Note_01'},{'settings','设置','INV_Misc_Book_09'},{'help','说明','INV_Misc_Book_09'}}
local TAB_W,TAB_STEP=80,84 -- seven tabs inside the 620px panel
UI.tabs={}
local help={
 '建议：前三建议，下面依次为 ! 漏交、! 紧急/即将掉经验、遗留可交、顺路可交。',
 '[漏] 当前指南的交付步已经过/跳过（红）；[遗] 上一本指南留下的可交任务（金）。',
 '[衰] 已/将掉经验，含“等到规划交付时会掉经验”的预测；[急] 附近或 RXP 即将交付。',
 '[后] 规划稍后交（灰，不催）；[早] 等级领先可提前（绿）；[顺] 交付在接下来几步的区域。',
 '[敌] 敌对主城副本：灰显，不进前三、不提醒、不占副本名额。',
 '左键：展开/收起；右键或 Shift+左键：设为箭头目标；行尾箭头 = 当前目标。',
 '路线：输入中英文区域名或点 [去] 区域；[跑] [飞] [船] [艇] [铁] 为交通方式。',
 '飞行需已开通两端飞行点；箭头到达半径内自动下一步，最后一步后清除。',
 '路线权重默认 跑 2 / 飞 1 / 船艇 3（设置“路线”组）；不估算耗时。',
 '顶部：距下一级经验、前三合计（占剩余百分比）、休息经验；未知项不显示。',
 'RXP 步骤让你接但实际接不到时，会标出原因（等级不足 / 缺前置 / 需重接前置），展开看详情。',
 'RXP 跳步提示（设置→RXP“显示 RXP 跳步提示”，默认开）：当前和后几步标 [跳过·缺前置] [跳过·没有此任务] [跳过·已交过] [等级不足·N级可接] [职业/阵营不符]，连续可跳时写“可直接跳到第 N 步”（RXP 窗口里的步号）。',
 '/nsa rxpskip 或建议页 [点此让 RXP 跳过去]：只在你输入/点击时让 RXP 跳到下一可做步，从不自动跳步；等级不足的步到级后提示消失，可回去做。',
 '任务日志每条有 可放弃 / 保留 / 看进度 建议和一行理由；副本任务在地下城指南里默认保留。',
 '/nsa abandon 或“放弃”页：勾选列表默认全不勾，确认框列出任务名后才放弃；战斗中不可用。',
 '补给合并为一行；宠物食物只计入符合宠物食性的物品，水/面包不影响判断。',
 '装备估算只在加载 GearInsight 时显示，只展示，不计分。',
 '设置：分组显示；百分比项输入 20 即 20%；滑块松开鼠标后才保存。',
 '接交任务和 RXP 翻步会实时刷新（含战斗中）；“战斗中隐藏浮窗”只隐藏浮窗；/nsa refresh 手动刷新。',
}
local commands={
 '/nsa 或 /nextstep：开关面板；src：来源；refresh：刷新；perf：性能。',
 '/nsa set 名称 值：例 /nsa set groupPenalty 20（=20%）。',
 '/nsa overlay [lock|unlock|scale N|opacity N|hideInCombat true/false]',
 '/nsa arrow：开关箭头；/nsa arrow clear 或 /nsa clear：清除路线箭头。',
 '/nsa abandon：打开放弃勾选列表；仅为建议，确认前不会放弃任何任务。',
 '/nsa rxpskip：让 RXP 跳到下一可做步（仅手动，战斗中不可用；RXP 无 SetStep 时只提示）。',
 '默认自动记录升级数据；/nsa stats 查看统计；/nsa snapshot 快照；/nsa export 摘要。',
 '小地图左键：面板；右键：浮窗；拖动：保存按钮位置。',
}
local function zoneOf(c)
 if c.kind=="dungeon" then return (ns.Routes:DungeonZone(c)) end
 local p=ns.Bundles:Location(c)
 return (p and p.zone) or c.zone
end
local function adviceGroups(r,inTop)
 local groups={forgotten={},urgent={},legacy={},onroute={}}
 local seen={}
 for _,c in ipairs(r.candidates or r.turnins or {}) do
  local id=identity(c); local f=c.flags or {}
  local dedupe=c.questId and "q:"..c.questId or id
  if not inTop(c) and not seen[dedupe] then
   local list
   if f.forgotten then list=groups.forgotten
   elseif c.urgentTurnin or (c.stage=="progress" and f.decayBeforeTurnin) then list=groups.urgent
   elseif c.legacyTurnin then list=groups.legacy
   elseif f.onRoute and c.stage=="turnin" then list=groups.onroute end
   if list then seen[dedupe]=true; list[#list+1]=c end
  end
 end
 local function less(a,b) return ns.Rank:Less(a,b) end
 for _,list in pairs(groups) do table.sort(list,less) end
 return groups
end
local function buildRoutes()
 local r=ns.Advisor.result or {};local candidate
 if UI.selected then for _,c in ipairs(r.candidates or {}) do if c.key==UI.selected.key then candidate=c;break end end end
 candidate=candidate or (r.top or {})[1]
 local chips,seen={},{}
 for _,c in ipairs(r.top or {}) do
  local z=zoneOf(c)
  if z and ns.Routes:Zone(z) and not seen[z] then seen[z]=true;chips[#chips+1]=z end
 end
 for _,z in ipairs(chips) do add("    [去] "..z,{chip=z,text="设为目的地："..z},"link") end
 local route=ns.Routes:Refresh(candidate,UI.routeDestination,UI.walking)
 add(route and route.message or '路线未知：暂无脱战缓存',nil,'status')
 if route and route.known then add(tostring(route.from)..' → '..tostring(route.to),nil,'meta') end
 if route and not route.known then
  if route.unknownZone then add('未收录区域：'..tostring(route.unknownZone),nil,'status') end
  if route.suggest and #route.suggest>0 then add('可用的已知区域：'..table.concat(route.suggest,'、'),nil,'meta') end
 end
 local hop=ns.Arrow and ns.Arrow.routeHop
 if route then
  for i,step in ipairs(route.steps) do
   local mark=hop and hop.title==step.title and (' '..ARROW_MARK) or ''
   local tip=step.title..(step.location and '' or '\n（无坐标：箭头会跳到下一个有坐标的步骤）')
   add(i..'. ['..tostring(step.label or '?')..'] '..step.title..mark,{hop=step,route=route,index=i,text=tip},'route')
  end
 end
end
local function buildSettings()
 for _,g in ipairs(ns.Settings.groups) do
  if collapsed.settings[g.name]==nil then collapsed.settings[g.name]=g.collapsed end
  local open=not collapsed.settings[g.name]
  add((open and "- " or "+ ")..g.name,{settingGroup=g.name,text=g.name.."\n点击"..(open and "收起" or "展开")},"section")
  if open then
   for _,spec in ipairs(g.specs) do
    add(spec.label..'  '..ns.Settings:Format(spec,ns.Settings:Get(spec.key)),{setting=spec,text=spec.key},'setting')
   end
   add('    恢复本组默认',{resetGroup=g.name,text='将「'..g.name..'」组恢复为默认值'},'link')
  end
 end
end
local function buildHelp()
 for _,text in ipairs(help) do add(text,nil,'help') end
 local open=not collapsed.help.commands
 add((open and '- ' or '+ ')..'命令 · '..#commands,{helpGroup='commands',text='点击'..(open and '收起' or '展开')},'section')
 if open then for _,text in ipairs(commands) do add('    '..text,nil,'help') end end
 add('没有自动移动/乘机/接交任务；绝不自动放弃任务：只放弃你勾选并在确认框点了确认的任务。',nil,'help')
end
-- 0.6.2 RXP corrections: header carries the first short tag; rows expand to details.
local function corrections(r)
 local list=r.corrections or {}
 if #list==0 then return end
 local first=list[1]
 local title="! RXP 纠正：["..tostring(first.acceptBlock.tag).."] "..tostring(first.title)..(#list>1 and " 等" or "")
 section("corrections",title,#list,function() for _,c in ipairs(list) do action(c) end end)
end
-- 0.6.3 RXP 跳步提示: one line per tagged step (current + next few shown steps), then the
-- jump line. Step numbers are the ones painted in the RXP window. Toggle: rxpSkipHints.
function UI.StepHintText(e,h)
 return (h and e==h.current and "当前" or "").."第 "..tostring(e.n).." 步 ["..tostring(e.tag).."] "..tostring(e.title)
end
local function rxpSkipLines(r)
 local h=r.rxpSkip
 if not (ns.db.rxpSkipHints and type(h)=="table" and h.ready and h.trusted) then return end
 for _,e in ipairs(h.display or {}) do
  local head=UI.StepHintText(e,h)
  local tip=head.."\n"..tostring(e.reason)..(e.later and "\n不是永久跳过：到级后提示消失，可回去做。" or "")
  add(head.." — "..tostring(e.reason),{text=tip,rxpHint=e},"rxphint")
 end
 if h.more then add("    另有 "..h.more.." 步也做不了（/nsa src 查看）",nil,"rxphint") end
 local jump=h.jump
 local tip="只在你点击时调用 RXP 的公开 SetStep（原始序号 "..tostring(jump and jump.raw).."）；从不自动跳步。/nsa rxpskip 同效；战斗中不可用。"
 if jump and h.chain>=2 then
  local text="可直接跳到第 "..jump.n.." 步（连续 "..h.chain.." 步可跳过"..(jump.kind=="unverified" and "；该步资格未核实" or "").."）"
  if h.setStep then add(text.." · [点此让 RXP 跳过去]",{rxpAdvance=true,text=text..h.laterNote.."\n"..tip},"link")
  else add(text.."；请在 RXP 窗口手动选",{text=text..h.laterNote.."\nRXP 没有公开的 SetStep：只提示，不改 RXP。"},"rxphint") end
 elseif jump and h.chain==1 and h.setStep then
  add("下一可做：第 "..jump.n.." 步 · [点此让 RXP 跳过去]",{rxpAdvance=true,text="当前步可跳过"..h.laterNote.."\n"..tip},"link")
 elseif h.noneLeft then
  add("本章已无下一步可做（剩下 "..h.chain.." 步都可跳过）",{text="本章剩下的显示步骤都做不了；在 RXP 里换下一本指南。"..h.laterNote},"rxphint")
 end
end
-- 0.6.2 abandon checklist (session-only check state, all unchecked by default).
UI.abandonChecks={}
local TIER_COLOR={["可放弃"]="|cffff7f50",["看进度"]="|cffffd100",["保留"]="|cff66dd66"}
local function buildAbandon()
 local AB=ns.Abandon
 local api=AB:API()
 add('仅为建议，确认前不会放弃任何任务；默认全不勾，保留项只作对照。',nil,'meta')
 if not api.ok then add('此客户端缺少放弃接口（'..table.concat(api.missing,'、')..'）：只显示建议，无法放弃。',nil,'status') end
 if ns.Compat.Combat() then add('战斗中不可放弃；脱战后再确认。',nil,'status') end
 if AB.lastError then add('放弃建议计算失败；/nsa src 查看来源',{text=tostring(AB.lastError)},'status') end
 local list=AB.list
 if not ns.Advisor.result or not list then add('暂无结果；点“刷新建议”或 /nsa refresh。',nil,'status'); return end
 local groups={[AB.DROP]={},[AB.WATCH]={},[AB.KEEP]={}}
 for _,e in ipairs(list) do local g=groups[e.tier]; if g then g[#g+1]=e end end
 local selected=0;for _ in pairs(UI.abandonChecks) do selected=selected+1 end
 add('[放弃所选 '..selected..' 个…] 先核对名单',{abandonConfirm=true,text='打开既有确认框；仅勾选不会放弃。'},'link')
 local live={}
 for _,tier in ipairs({AB.DROP,AB.WATCH,AB.KEEP}) do
  local g=groups[tier]
  local checkable=tier~=AB.KEEP
  add(TIER_COLOR[tier]..tier..' · '..#g..'|r'..(checkable and '' or '（不可勾选，仅对照）'),{text=tier..' · '..#g},'tier')
  for _,e in ipairs(g) do
   if checkable then live[e.questId]=true end
   local prog=e.progress and (' '..e.progress.done..'/'..e.progress.total) or ''
   local tip=tostring(e.title)..'（'..e.questId..'）\n'..tier..'：'..e.reason..(e.hint and ('\n'..e.hint) or '')
   add('    '..TIER_COLOR[tier]..'['..tier..']|r '..tostring(e.title)..prog..' — '..e.reason,{abandonEntry=e,checkable=checkable,text=tip},'abandon')
  end
  if #g==0 then add('    暂无',nil,'empty') end
 end
 for id in pairs(UI.abandonChecks) do if not live[id] then UI.abandonChecks[id]=nil end end
 local n=0; for _ in pairs(UI.abandonChecks) do n=n+1 end
 add('    [放弃所选 '..n..' 个…] 打开确认框（列出确切任务名）',{abandonConfirm=true,text='先列出确切任务名和 ID，点“确认放弃”后才放弃；战斗中不可用'},'link')
 local log=type(ns.db.abandonLog)=='table' and ns.db.abandonLog or {}
 for i=#log,math.max(1,#log-2),-1 do
  local x=log[i]
  add('最近放弃：'..tostring(x.title)..'（'..tostring(x.questId)..'）'..(x.hint and ('；'..x.hint) or ''),nil,'meta')
 end
end
-- Search only live accepted/scanned quests by name; an exact ID may query Questie.
-- No static third-party database is copied or enumerated.
function UI:SearchQuests(query,r)
 local term=tostring(query or ''):match('^%s*(.-)%s*$'):lower()
 local pool={}
 for id,q in pairs(ns.Quests.logIndex or {}) do pool[id]={id=id,title=q.title,active=q} end
 for _,c in ipairs((r and r.rxp) or {}) do
  local id=c.questId
  if id then pool[id]=pool[id] or {id=id,title=c.title}; pool[id].rxp=c end
 end
 local exact=tonumber(term)
 if exact and exact>0 and exact==math.floor(exact) and not pool[exact] then
  local meta=ns.AdapterQuestie:GetQuest(exact)
  if meta then pool[exact]={id=exact,title=meta.name} end
 end
 local result={}
 for id,q in pairs(pool) do
  if term=='' or tostring(id)==term or (not exact and tostring(q.title):lower():find(term,1,true)) then
   q.status=q.active and (q.active.complete and '可交付' or '已接') or (ns.Quests:IsDone(id) and '已交过' or '未接/资格待核实')
   q.block=ns.Quests:AcceptBlock(id)
   result[#result+1]=q
  end
 end
 table.sort(result,function(a,b)return a.id<b.id end)
 return result
end
local function searchLines(r)
 local results=UI:SearchQuests(UI.searchText,r)
 add('检索结果 · '..#results..'（名称查已接/RXP扫描任务；编号可查Questie）',nil,'meta')
 for i,q in ipairs(results) do
  if i>50 then add('结果超过50条，请缩小关键词。',nil,'meta');break end
  local title=q.title..'（'..q.id..'） · '..q.status
  local detail=q.block and q.block.detail or '未发现明确接取阻碍；以NPC实际提供为准。'
  if q.active then
   local done,total=ns.Compat.QuestProgress(q.id,q.active.logIndex)
   detail=q.active.complete and '目标已完成，接下来交付。' or (done and ('目标计数 '..done..'/'..total) or '目标进度暂未读到；请核对游戏任务日志。')
  end
  local npc=ns.AdapterQuestie:StartNPC(q.id)
  local route=q.rxp and ('RXP扫描中 · 第 '..tostring(q.rxp.routeIndex or '?')..' 步') or '当前RXP扫描未命中；不代表整包永远不用'
  add(title,{text=title..'\n'..detail..'\n'..route},'detail')
  add('    '..detail,{text=detail..(npc and ('\n接取NPC：'..npc) or '')},'detail')
  if npc then add('    接取NPC：'..npc,{text=route},'detail') end
 end
 if #results==0 then add('未找到：可输入准确任务ID；未收录不等于任务不存在。',nil,'status') end
end
local function buildLines()
 lines={};rendered={}; UI.lines=lines
 if ns.lastError then add("最近刷新失败；/nsa src 检查来源",{text=tostring(ns.lastError)},"status") end
 local tab=ns.db.lastTab
 if UI.searchBox then
  for _,w in ipairs({UI.searchBox,UI.searchClear,UI.searchLabel}) do if tab=='quests' then w:Show() else w:Hide() end end
 end
 if UI.destination then
  local show=tab=='routes'
  for _,w in ipairs({UI.destination,UI.routeButton,UI.walkButton,UI.clearButton}) do if show then w:Show() else w:Hide() end end
 end
 if tab=='settings' then buildSettings();return
 elseif tab=='help' then buildHelp();return
 elseif tab=='routes' then buildRoutes();return
 elseif tab=='abandon' then buildAbandon();return end
 local r=ns.Advisor.result
 if not r then add("暂无结果；点“刷新建议”或 /nsa refresh 手动刷新。",nil,"status"); return end
 if not ns.isHunter or (r.level or 0)>=60 then add("范围提示：面向猎人 1–60 练级，当前仅供参考。",nil,"status") end
 if not ns.AdapterQuestie:IsReady() then add("Questie 未就绪；未知资格任务不计副本经验。",nil,"status") end
 if ns.db.debug then
  add("等级 "..tostring(r.level).." | "..tostring(r.logSource).." | 装备："..ns.Gear:Source(),nil,"debug")
  if (r.eqPending or 0)>0 then add("当前装备 "..r.eqPending.." 槽待缓存，相关提升暂不计算。",nil,"debug") end
  if ns.Supplies.dietUnknown then add("宠物食性未知：不显示宠物食物提醒。",nil,"debug") end
 end
 local topKeys,topQuests={},{}
 for _,c in ipairs(r.top or {}) do topKeys[identity(c)]=true; if c.questId then topQuests[c.questId]=true end end
 local function inTop(c) return topKeys[identity(c)] or (c.questId and topQuests[c.questId]) end
 local function lower(list)
  local n=0
  for _,c in ipairs(list) do action(c); n=n+1 end
  if n==0 then add("    暂无动作",nil,"empty") end
 end
 if tab=="advice" then
  local xp=ns.Advisor:XPLine(r)
  if xp then add(xp,{text=xp.."\n括号内为前三合计占本级剩余经验的比例（近似）"},"meta") end
  -- 0.6.14: profession cooldowns (Salt Shaker / Transmute: Arcanite), open by default.
  if ns.Cooldowns then
   if ns.db.sections.cooldowns==nil then ns.db.sections.cooldowns=true end
   local cdList=ns.Cooldowns.list or {}
   section("cooldowns","专业冷却",#cdList,function()
    for _,e in ipairs(cdList) do
     local ok,line=pcall(ns.Cooldowns.Line,ns.Cooldowns,e)
     if ok and line then add("    "..line,{text=line.."\n按上次使用时间推算；工具在背包里时读游戏实时冷却。/nsa cd 在聊天框查看。"},"detail") end
    end
   end)
  end
  local snap=ns.db.analysisSnapshot
  section('ai_review','AI 路线复盘（游戏外评估）',snap and ('快照 #'..tostring(snap.sequence or '?')) or '待采样',function()
   add('自动记录任务与 RXP 状态；/reload 或退出后落盘。',nil,'meta')
   if snap then
    local review=snap.review or ns.Snapshot:ReviewSummary(snap)
    add(('任务 %d · 可交 %d · 目标进度未知 %d'):format(review.questCount,review.readyCount,review.unknownObjectiveCount),nil,'meta')
    add('采样时间戳 '..tostring(snap.capturedAt)..'；这不是磁盘存盘确认。',nil,'meta')
    if snap.persistenceNote then add('退出接口异常：保留的是较早快照，请核对采样时间。',nil,'alert') end
   end
   add('[准备评估快照]',{prepareReview=true,text='重新采集本插件数据；随后 /reload 并告诉助手。不会自动重载、调用 AI、跳步或放弃任务。'},'link')
   add('重载后告诉助手：读取最新存档，评估下一步。此处不是 AI 结论。',nil,'meta')
  end)
  local supply,supplyTip=ns.Supplies:Line()
  if supply then add("! 补给："..supply,{text=supplyTip},"alert") end
  local ab=r.abandon
  if ab then
   local names={}
   for _,a in ipairs(ab.candidates) do names[#names+1]=tostring(a.title).."（"..a.reason.."）" end
    local text=("! 任务日志 %d"):format(ab.count)..(ab.max and ("/"..ab.max) or "（上限未核实）")..(#names>0 and "：可考虑放弃 "..table.concat(names,"、") or "")
   add(text,{text=text.."\n仅为建议：本插件绝不会自动放弃任务；/nsa abandon 勾选并确认后才放弃。"},"alert")
  end
  rxpSkipLines(r)
  corrections(r)
  section("top3","前三建议",#(r.top or {}),function()
   for i,c in ipairs(r.top or {}) do action(c,i) end
   if #(r.top or {})==0 then add("    当前没有可推荐动作；/nsa src 查看来源。",nil,"empty") end
  end)
  local g=adviceGroups(r,inTop)
  if #g.forgotten>0 then add("! 漏交 · "..#g.forgotten,{text="当前指南的交付/完成步骤已经过或跳过"},"alert"); for _,c in ipairs(g.forgotten) do action(c) end end
  if #g.urgent>0 then add("! 紧急 / 即将掉经验 · "..#g.urgent,{text="已掉/将掉经验，或交付 NPC 在附近 / RXP 即将交付"},"alert"); for _,c in ipairs(g.urgent) do action(c) end end
  if #g.legacy>0 then add("遗留可交 · "..#g.legacy,{text="上一本 RXP 指南留下、当前指南不会再交的已完成任务"},"legacy"); for _,c in ipairs(g.legacy) do action(c) end end
  if #g.onroute>0 then section("onroute","顺路可交",#g.onroute,function() for _,c in ipairs(g.onroute) do action(c) end end) end
  return
 end
 if tab=='quests' then
  if UI.searchText and UI.searchText~='' then searchLines(r);return end
  local ledger=r.taskLedger
  if ledger and ns.TaskLedger then
   add('已接任务整理 · '..ledger.total..'；分类只作建议，放弃仍需勾选确认。',nil,'meta')
   for _,key in ipairs(ns.TaskLedger.order) do
    local g=ledger.groups[key] or {}
    section('tasks_'..key,ns.TaskLedger.labels[key],#g,function()
     for _,e in ipairs(g) do
      local progress=e.progress and (' '..e.progress.done..'/'..e.progress.total) or ''
      local tip=e.title..'（'..e.id..'）\n'..e.reason..'\n经验：'..(e.xp and ('约 '..e.xp) or '未知')
      local id='task:'..e.id
      local reward=e.xp and (' · 约'..number(e.xp)..'经验') or ' · 经验未知'
      add('    '..(expanded[id] and '- ' or '+ ')..e.title..progress..reward,
       {row=id,text=tip..'\n左键展开理由；清理请到放弃页勾选确认。'},'detail')
      if expanded[id] then add('        '..e.reason,{text=tip},'detail') end
     end
     if #g==0 then add('    暂无',nil,'empty') end
    end)
   end
  end
  corrections(r)
  if ledger and ns.TaskLedger then
   if (ledger.counts.drop or 0)>0 then
    add('[查看清理候选并确认…]',{taskCleanup=true,text='前往放弃页；仅切换页面，不勾选、不放弃任何任务。'},'link')
   end
   local open=ns.db.sections.tasks_details
   add((open and '- ' or '+ ')..'更多详情 · 行程 / 旧任务列表 / RXP',
    {section='tasks_details',text='旧任务列表与上方分类可能重复；需要时展开查看路线、经验和RXP细节。'},'section')
   if not open then return end
  end
  for _,b in ipairs(r.bundles or (r.bundle and {r.bundle}) or {}) do bundleLines(b) end
  section("turnins","可交任务",#(r.turnins or {}),function() for _,c in ipairs(r.turnins or {}) do action(c) end end)
  section("inprogress","进行中",#(r.inprogress or {}),function() lower(r.inprogress or {}) end)
  local route={}; local routeKeys,routeQuests={},{}
  for _,c in ipairs(r.rxp or {}) do
   if not routeKeys[identity(c)] and not (c.questId and routeQuests[c.questId]) then
    route[#route+1]=c; routeKeys[identity(c)]=true; if c.questId then routeQuests[c.questId]=true end
   end
  end
  if r.nextRXP and not routeKeys[identity(r.nextRXP)] and not (r.nextRXP.questId and routeQuests[r.nextRXP.questId]) then route[#route+1]=r.nextRXP end
  section("rxp","RXP 详情",#route,function()
   add("    "..tostring(r.rxpGuide or "无指南").." / 第 "..tostring(r.rxpStep or "?").." 步",nil,"meta")
   lower(route)
  end)
  return
 end
 if tab=="dungeons" then
  local prompts=ns.db.dungeonPrompt and ns.DungeonPrompt.prompts or {}
  if #prompts>0 then
   section("dungeonPrompt","副本准备提示",#prompts,function()
    for _,p in ipairs(prompts) do
     add("    "..p.title.." · 待接 "..#p.quests,{text=ns.DungeonPrompt:Details(p)},"notice")
     for line in ns.DungeonPrompt:Details(p):gmatch("[^\n]+") do add("    "..line,{text=line},"detail") end
     add("    [已读] 关闭此提示",{dismissPrompt=p.key,text="从本次会话的提示列表移除（不会再次提醒）"},"link")
    end
   end)
  end
  -- 0.6.14: Claude's per-dungeon quest plans (DungeonAdvice.lua). Active ones first, open by default.
  if ns.DungeonPlan then
   local plans=ns.DungeonPlan:Plans()
   if ns.db.sections.dungeonPlans==nil then ns.db.sections.dungeonPlans=true end
   local active=0; for _,p in ipairs(plans) do if p.status=="active" then active=active+1 end end
   section("dungeonPlans","副本任务计划（要接哪些）",active,function()
    for _,p in ipairs(plans) do
     if p.status=="active" then
      local okL,lines=pcall(ns.DungeonPlan.Lines,ns.DungeonPlan,p.d)
      for _,l in ipairs(okL and lines or {}) do add("    "..l.text,{text=l.tip or l.text},l.kind or "detail") end
      add("    [打完了 / 不打了，不再显示]",{planStatus=p.d.key,planTo="done",text="把这个副本从计划里移走；以后要打可以在下面恢复"},"link")
     end
    end
    for _,p in ipairs(plans) do
     if p.status~="active" then
      add("    （已打完）"..p.d.name.."  [恢复]",{planStatus=p.d.key,planTo="active",text="重新显示这个副本的任务计划"},"link")
     end
    end
    if #plans==0 then add("    暂无计划",nil,"empty") end
   end)
  end
  section("dungeons","窗口内副本",#(r.dungeons or {}),function() for _,c in ipairs(r.dungeons or {}) do action(c) end end)
  return
 end
end
local COLORS={section="|cffffd100",status="|cffff9933",detail="|cffb8b8b8",alert="|cffff4040",legacy="|cffffd100",
 meta="|cff99ccff",link="|cff66ccff",notice="|cffffffff",route="|cffffffff",setting="|cffffffff",help="|cffffffff",
 tier="|cffffffff",abandon="|cffffffff",rxphint="|cffff9966"}
local function render()
 if not frame then return end
 local off=FauxScrollFrame_GetOffset(scroll) or 0
 local max=math.max(0,#lines-NROWS)
 local clamped=math.max(0,math.min(off,max))
 if off~=clamped then
  off=clamped; scroll.offset=off
  if FauxScrollFrame_SetOffset then FauxScrollFrame_SetOffset(scroll,off) end
  if scroll.SetVerticalScroll then scroll:SetVerticalScroll(off*ROW_H) end
 end
 FauxScrollFrame_Update(scroll,#lines,NROWS,ROW_H)
 for i=1,NROWS do
  local line=lines[i+off]; local row=rows[i]
  if line then
   row.data=line.data or {text=line.text}
   row.checkbox:Hide();row.slider:Hide();row.pending=nil
   if row.data.setting then
    local spec=row.data.setting;local value=ns.Settings:Get(spec.key)
    row.settingUpdate=true
    if spec.lo then row.slider:SetMinMaxValues(spec.lo,spec.hi);row.slider:SetValueStep(spec.step);row.slider:SetValue(value);row.slider:Show()
    else row.checkbox:SetChecked(value);row.checkbox:Show() end
    row.settingUpdate=false
   elseif row.data.abandonEntry and row.data.checkable then
    row.checkbox:SetChecked(UI.abandonChecks[row.data.abandonEntry.questId] and true or false);row.checkbox:Show()
   end
   local f=line.data and line.data.fields
   local width=W-70
   if f then width=205 elseif row.data.setting then width=320 elseif row.data.abandonEntry then width=W-110 end
   row.text:SetWidth(width)
   row.text:SetText((line.color or COLORS[line.kind] or "|cffffffff")..(f and f.name or line.text).."|r")
   row.xp:SetText(f and f.xp or ""); row.group:SetText(f and f.group or "")
   row.distance:SetText(f and f.distance or ""); row.warning:SetText(f and "|cffff9933"..f.warning.."|r" or "")
   row:Show()
  else row.data=nil;row.checkbox:Hide();row.slider:Hide(); row:Hide() end
 end
end
function UI:RouteTo(c)
 if not c then return end
 UI.selected=c
 local zone=zoneOf(c)
 UI.routeDestination=zone
 if UI.destination then UI.destination:SetText(zone or "") end
 UI:SetTab('routes')
end
local function onRowClick(self,button)
 local d=self.data
 if not d then return end
 local shift=type(IsShiftKeyDown)=="function" and IsShiftKeyDown() and true or false
 local target=button=="RightButton" or (shift and (button==nil or button=="LeftButton"))
 if d.hop then ns.Routes:Select(d.hop,d.route,d.index)
 elseif d.chip then UI.routeDestination=d.chip; if UI.destination then UI.destination:SetText(d.chip) end
 elseif d.resetGroup then ns.Settings:ResetGroup(d.resetGroup)
 elseif d.settingGroup then collapsed.settings[d.settingGroup]=not collapsed.settings[d.settingGroup]
 elseif d.helpGroup then collapsed.help[d.helpGroup]=not collapsed.help[d.helpGroup]
 elseif d.dismissPrompt then ns.DungeonPrompt:Dismiss(d.dismissPrompt); ns.Overlay:Update(ns.Advisor.result)
 elseif d.planStatus then ns.DungeonPlan:SetStatus(d.planStatus,d.planTo)
 elseif d.routeTo then UI.HideOwnTooltip(); UI:RouteTo(d.routeTo); return
 elseif d.abandonEntry then
  -- Toggles a check only; nothing is abandoned without the confirm dialog.
  if not d.checkable then return end
  local id=d.abandonEntry.questId
  UI.abandonChecks[id]=(not UI.abandonChecks[id]) or nil
 elseif d.prepareReview then ns.Export:PrepareReview()
 elseif d.abandonConfirm then UI.HideOwnTooltip(); UI:ShowAbandonConfirm(); UI:Refresh(); return
 elseif d.rxpAdvance then
  -- 0.6.3: hardware click on our own row -> RXP public SetStep (or a hint). Never automatic.
  UI.HideOwnTooltip(); ns.RXPCheck:Advance("button"); return
 elseif d.taskCleanup then UI.HideOwnTooltip(); UI:SetTab('abandon'); return
 elseif d.section then ns.db.sections[d.section]=not ns.db.sections[d.section]
 elseif d.row then
  if target and d.candidate then
   -- Only an explicit right-click / Shift+click retargets the arrow.
   UI.selected=d.candidate;UI.routeDestination=nil;if UI.destination then UI.destination:SetText("") end
   ns.Arrow:Select(d.candidate)
  else expanded[d.row]=not expanded[d.row] end
 else return end
 UI.HideOwnTooltip(); UI:Refresh()
end
UI.OnRowClick=onRowClick
local function create()
 frame=CreateFrame("Frame","NextStepAdvisorFrame",UIParent,BackdropTemplateMixin and "BackdropTemplate" or nil)
 UI.frame=frame; UI.RegisterOwn(frame); frame:SetSize(W,H); frame:SetPoint("CENTER"); frame:SetFrameStrata("DIALOG")
 frame:SetMovable(true); frame:EnableMouse(true); frame:SetClampedToScreen(true); frame:RegisterForDrag("LeftButton")
 frame:SetScript("OnDragStart",frame.StartMoving)
 frame:SetScript("OnDragStop",function(self)
  self:StopMovingOrSizing(); local p,_,rp,x,y=self:GetPoint(); ns.db.frame={p=p,rp=rp,x=x,y=y}
 end)
 frame:SetScript("OnHide",function() UI.HideOwnTooltip() end)
 if frame.SetBackdrop then frame:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",
  tile=true,tileSize=32,edgeSize=32,insets={left=8,right=8,top=8,bottom=8}}) end
 if frame.SetBackdropColor then frame:SetBackdropColor(0.06,0.075,0.10,0.96) end
 local pos=ns.db.frame
 if pos.p then
  local ok=pcall(function() frame:ClearAllPoints(); frame:SetPoint(pos.p,UIParent,pos.rp,tonumber(pos.x) or 0,tonumber(pos.y) or 0) end)
  if not ok then frame:ClearAllPoints(); frame:SetPoint("CENTER") end
 end
 table.insert(UISpecialFrames,"NextStepAdvisorFrame")
 local title=frame:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
 title:SetPoint("TOPLEFT",20,-20); title:SetText("下一步建议")
 local version=frame:CreateFontString(nil,"OVERLAY","GameFontDisableSmall")
 version:SetPoint("LEFT",title,"RIGHT",10,0); version:SetText(ns.VERSION); UI.versionText=version
 local close=CreateFrame("Button",nil,frame,"UIPanelCloseButton"); close:SetPoint("TOPRIGHT",-6,-8)
 local refresh=CreateFrame("Button",nil,frame,"UIPanelButtonTemplate")
 refresh:SetSize(80,22); refresh:SetPoint("TOPRIGHT",-48,-18); refresh:SetText("刷新建议")
 refresh:SetScript("OnClick",function() ns.MarkDirty("all"); ns.Flush() end)
 local hint=frame:CreateFontString(nil,"OVERLAY","GameFontDisableSmall")
 hint:SetPoint("BOTTOMLEFT",20,18); hint:SetText("点击展开 · 悬停看理由 · 右键设箭头（建议行）")
 for i,t in ipairs(tabs) do
  local b=CreateFrame('Button',nil,frame);UI.tabs[t[1]]=b;UI.RegisterOwn(b)
  b:SetSize(TAB_W,24);b:SetPoint('TOPLEFT',20+(i-1)*TAB_STEP,-48)
  b.bg=b:CreateTexture(nil,'BACKGROUND');b.bg:SetAllPoints();b.bg:SetTexture('Interface\\Buttons\\WHITE8X8')
  b.accent=b:CreateTexture(nil,'ARTWORK');b.accent:SetTexture('Interface\\Buttons\\WHITE8X8');b.accent:SetSize(TAB_W,2);b.accent:SetPoint('BOTTOM')
  local icon=b:CreateTexture(nil,'ARTWORK');icon:SetSize(14,14);icon:SetPoint('LEFT',7,0);icon:SetTexture('Interface\\Icons\\'..t[3])
  local label=b:CreateFontString(nil,'OVERLAY','GameFontNormalSmall');label:SetPoint('LEFT',icon,'RIGHT',7,0);label:SetText(t[2])
  b:SetScript('OnClick',function() UI:SetTab(t[1]) end)
 end
 UI.destination=CreateFrame('EditBox',nil,frame,'InputBoxTemplate');UI.destination:SetSize(200,20);UI.destination:SetPoint('TOPLEFT',24,-74);UI.destination:SetAutoFocus(false)
 UI.destination:SetScript('OnEnterPressed',function(self) UI.routeDestination=self:GetText()~='' and self:GetText() or nil;self:ClearFocus();UI:Refresh() end)
 UI.routeButton=CreateFrame('Button',nil,frame,'UIPanelButtonTemplate');UI.routeButton:SetSize(110,20);UI.routeButton:SetPoint('LEFT',UI.destination,'RIGHT',8,0);UI.routeButton:SetText('查询 / 默认建议')
 UI.routeButton:SetScript('OnClick',function() UI.routeDestination=UI.destination:GetText()~='' and UI.destination:GetText() or nil;UI:Refresh() end)
 UI.walkButton=CreateFrame('Button',nil,frame,'UIPanelButtonTemplate');UI.walkButton:SetSize(100,20);UI.walkButton:SetPoint('LEFT',UI.routeButton,'RIGHT',6,0);UI.walkButton:SetText('仅跑路：关')
 UI.walkButton:SetScript('OnClick',function(self) UI.walking=not UI.walking;self:SetText(UI.walking and '仅跑路：开' or '仅跑路：关');UI:Refresh() end)
 UI.clearButton=CreateFrame('Button',nil,frame,'UIPanelButtonTemplate');UI.clearButton:SetSize(90,20);UI.clearButton:SetPoint('LEFT',UI.walkButton,'RIGHT',6,0);UI.clearButton:SetText('清除箭头')
 UI.clearButton:SetScript('OnClick',function() ns.Arrow.selected=nil;ns.Arrow:ClearRoute();UI:Refresh() end)
 UI.searchLabel=frame:CreateFontString(nil,'OVERLAY','GameFontNormalSmall')
 UI.searchLabel:SetPoint('TOPLEFT',22,-80);UI.searchLabel:SetText('任务名 / ID')
 UI.searchBox=CreateFrame('EditBox',nil,frame,'InputBoxTemplate');UI.searchBox:SetSize(280,20);UI.searchBox:SetPoint('TOPLEFT',112,-74);UI.searchBox:SetAutoFocus(false)
 UI.searchBox:SetScript('OnEnterPressed',function(self)
  UI.searchText=self:GetText():match('^%s*(.-)%s*$');self:ClearFocus()
  if scroll then scroll.offset=0;scroll:SetVerticalScroll(0) end
  UI:Refresh()
 end)
 UI.searchClear=CreateFrame('Button',nil,frame,'UIPanelButtonTemplate');UI.searchClear:SetSize(110,20);UI.searchClear:SetPoint('LEFT',UI.searchBox,'RIGHT',10,0);UI.searchClear:SetText('清除 / 全部任务')
 UI.searchClear:SetScript('OnClick',function() UI.searchText=nil;UI.searchBox:SetText('');UI.searchBox:ClearFocus();UI:SetTab('quests') end)
 scroll=CreateFrame("ScrollFrame","NextStepAdvisorScroll",frame,"FauxScrollFrameTemplate")
 scroll:SetPoint("TOPLEFT",20,-98); scroll:SetPoint("BOTTOMRIGHT",-36,36)
 scroll:SetScript("OnVerticalScroll",function(self,off) UI.HideOwnTooltip(); FauxScrollFrame_OnVerticalScroll(self,off,ROW_H,render) end)
 rows={}
 for i=1,NROWS do
  local row=CreateFrame("Button",nil,frame); row:SetSize(W-60,ROW_H); UI.RegisterOwn(row)
  row:SetPoint("TOPLEFT",scroll,"TOPLEFT",0,-(i-1)*ROW_H)
  if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp","RightButtonUp") end
  local function field(x,width,font)
   local text=row:CreateFontString(nil,"OVERLAY",font or "GameFontHighlightSmall")
   text:SetPoint("LEFT",row,"LEFT",x,0); text:SetSize(width,ROW_H)
   text:SetJustifyH("LEFT"); text:SetWordWrap(false); return text
  end
  row.checkbox=CreateFrame('CheckButton',nil,row,'UICheckButtonTemplate');row.checkbox:SetSize(22,22);row.checkbox:SetPoint('RIGHT',-12,0)
  row.checkbox:SetScript('OnClick',function(self)
   local d=row.data
   if d and d.setting then ns.Settings:Set(d.setting.key,self:GetChecked() and true or false)
   elseif d and d.abandonEntry and d.checkable then
    UI.abandonChecks[d.abandonEntry.questId]=self:GetChecked() and true or nil; UI:Refresh()
   end
  end)
  local slider=CreateFrame('Slider',nil,row,BackdropTemplateMixin and 'BackdropTemplate' or nil);row.slider=slider
  slider:SetSize(190,16);slider:SetPoint('RIGHT',-12,0);slider:SetOrientation('HORIZONTAL')
  slider:EnableMouse(true)
  if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
  if slider.SetHitRectInsets then slider:SetHitRectInsets(-4,-4,-6,-6) end
  slider:SetThumbTexture('Interface\\Buttons\\UI-SliderBar-Button-Horizontal')
  if slider.SetBackdrop then slider:SetBackdrop({bgFile='Interface\\Buttons\\WHITE8X8'});slider:SetBackdropColor(.15,.2,.25,.8) end
  -- While dragging only the displayed value changes; the setting commits on mouse-up.
  slider:SetScript('OnValueChanged',function(_,value)
   if row.settingUpdate or not (row.data and row.data.setting) then return end
   local spec=row.data.setting
   row.pending=value
   local shown=ns.Settings:Normalize(spec,value)
   row.text:SetText("|cffffff99"..spec.label.."  "..ns.Settings:Format(spec,shown).."|r")
  end)
  slider:SetScript('OnMouseUp',function()
   if row.pending~=nil and row.data and row.data.setting then
    local value=row.pending; row.pending=nil
    ns.Settings:Set(row.data.setting.key,value)
   end
  end)
  row.text=field(0,205); row.xp=field(210,147); row.group=field(362,36)
  row.distance=field(402,98); row.warning=field(506,30)
  row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
  row:SetScript("OnClick",onRowClick)
  row:SetScript("OnEnter",function(self)
   if not self.data then return end
   GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:ClearLines()
   if self.data.item then GameTooltip:SetHyperlink("item:"..self.data.item)
   elseif self.data.text then GameTooltip:AddLine(self.data.text,1,1,1,true) end
   GameTooltip:Show()
  end)
  row:SetScript("OnLeave",function() GameTooltip:Hide() end); rows[i]=row
 end
 frame:Hide()
end
function UI:SetTab(key)
 if not self.tabs[key] then return end
 ns.db.lastTab=key
 if scroll then scroll.offset=0;if FauxScrollFrame_SetOffset then FauxScrollFrame_SetOffset(scroll,0) end;scroll:SetVerticalScroll(0) end
 self:Refresh()
end
function UI:IsShown() return frame and frame:IsShown() or false end
function UI:Refresh()
 if frame and frame:IsShown() then
  for key,b in pairs(self.tabs) do
   if b.bg.SetVertexColor then b.bg:SetVertexColor(.12,.25,.32,key==ns.db.lastTab and .95 or .35) end
   if key==ns.db.lastTab then b.accent:Show() else b.accent:Hide() end
  end
  -- Never dismiss bag/unit/other-addon tooltips: only ours.
  UI.HideOwnTooltip(); buildLines(); render()
 end
end
function UI:Open(candidate,bundle,prompt)
 if not frame then create() end
 ns.db.sections.top3=true
 if candidate then UI.routeDestination=nil;UI.destination:SetText("");UI.selected=candidate;ns.db.lastTab=candidate.kind=="dungeon" and "dungeons" or "advice";if candidate.kind=="dungeon" then ns.db.sections.dungeons=true end;expanded[identity(candidate)]=true end
 if candidate and candidate.acceptBlock then ns.db.sections.corrections=true end
 if bundle then ns.db.lastTab="quests";UI.searchText=nil;UI.searchBox:SetText("");ns.db.sections.tasks_details=true;expanded[bundle.key]=true end
 if prompt then ns.db.lastTab="dungeons";ns.db.sections.dungeonPrompt=true end
 -- 0.6.1: opening always re-reads everything (log, RXP step, position), in combat too.
 frame:Show(); ns.MarkDirty("all"); ns.Flush(); self:Refresh()
end
function UI:Toggle()
 if not frame then create() end
 if frame:IsShown() then frame:Hide() else
  frame:Show()
  ns.MarkDirty("all"); ns.Flush(); UI:Refresh()
 end
end
-- 0.6.2 /nsa abandon: open the checklist (fresh advice, every box unchecked).
function UI:OpenAbandon()
 if not frame then create() end
 UI.abandonChecks={}
 ns.db.lastTab='abandon'
 if scroll then scroll.offset=0; if FauxScrollFrame_SetOffset then FauxScrollFrame_SetOffset(scroll,0) end end
 frame:Show(); ns.MarkDirty("all"); ns.Flush(); self:Refresh()
end
function UI:SelectedAbandons()
 local out={}
 for _,e in ipairs(ns.Abandon.list or {}) do
  if e.tier~=ns.Abandon.KEEP and UI.abandonChecks[e.questId] then
   out[#out+1]={questId=e.questId,title=e.title,tier=e.tier,reason=e.reason,npc=e.npc}
  end
 end
 return out
end
local confirm
local function createConfirm()
 if confirm then return confirm end
 local d=CreateFrame("Frame","NextStepAdvisorAbandonConfirm",UIParent,BackdropTemplateMixin and "BackdropTemplate" or nil)
 confirm=d; UI.confirm=d; UI.RegisterOwn(d)
 d:SetSize(420,240); d:SetPoint("CENTER"); d:SetFrameStrata("FULLSCREEN_DIALOG"); d:EnableMouse(true)
 d:SetClampedToScreen(true); d:SetMovable(true); d:RegisterForDrag("LeftButton")
 d:SetScript("OnDragStart",d.StartMoving); d:SetScript("OnDragStop",d.StopMovingOrSizing)
 if d.SetBackdrop then d:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",
  tile=true,tileSize=32,edgeSize=32,insets={left=8,right=8,top=8,bottom=8}}) end
 local text=d:CreateFontString(nil,"OVERLAY","GameFontHighlight")
 text:SetPoint("TOPLEFT",20,-20); text:SetSize(380,170); text:SetJustifyH("LEFT"); text:SetWordWrap(true); d.text=text
 local yes=CreateFrame("Button",nil,d,"UIPanelButtonTemplate"); d.yes=yes
 yes:SetSize(150,24); yes:SetPoint("BOTTOMLEFT",30,16); yes:SetText("确认放弃")
 local no=CreateFrame("Button",nil,d,"UIPanelButtonTemplate"); d.no=no
 no:SetSize(100,24); no:SetPoint("BOTTOMRIGHT",-30,16); no:SetText("取消")
 no:SetScript("OnClick",function() d.list=nil; d:Hide() end)
 -- The ONLY abandon entry point: this hardware click, synchronously, one quest at a time.
 yes:SetScript("OnClick",function()
  local list=d.list; d.list=nil; d:Hide()
  if not list or #list==0 then return end
  local result=ns.Abandon:Execute(list)
  if not result.refused then UI.abandonChecks={} end
  UI:Refresh()
 end)
 d:Hide()
 table.insert(UISpecialFrames,"NextStepAdvisorAbandonConfirm")
 return d
end
-- Lists the exact names/IDs; nothing happens until 确认放弃 is clicked.
function UI:ShowAbandonConfirm()
 local list=self:SelectedAbandons()
 if #list==0 then ns.Print("没有勾选任何任务；没有放弃任何任务。"); return false end
 if ns.Compat.Combat() then ns.Print("战斗中不能放弃任务，请脱战后再试。"); return false end
 local api=ns.Abandon:API()
 if not api.ok then ns.Print("此客户端缺少放弃任务接口（"..table.concat(api.missing,"、").."），无法放弃。"); return false end
 local d=createConfirm()
 d.list=list
 local names={}
 for i,x in ipairs(list) do names[#names+1]=i..". "..tostring(x.title).."（"..x.questId.."，"..tostring(x.tier).."）" end
 d.text:SetText("确认放弃以下 "..#list.." 个任务？\n"..table.concat(names,"\n").."\n\n只有点“确认放弃”才会执行；执行前逐个按任务 ID 重新核对日志。")
 d.yes:SetText("确认放弃 "..#list.." 个")
 d:SetSize(420,math.min(460,130+18*#list))
 d:Show()
 return true
end
