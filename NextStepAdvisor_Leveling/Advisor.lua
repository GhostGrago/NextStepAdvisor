local _,ns=...
local C=ns.Compat
local A={counts={rebuild=0,regeo=0,supplies=0}}; ns.Advisor=A
local function questGear(c,eq)
  -- Quest gear is explanatory only. Without GearInsight there is no estimate (nil).
  c.gearEstimate=nil; c.gearPending=false
  if not ns.Gear:Available() then return end
  local base=ns.Dungeons.questIndex and ns.Dungeons.questIndex[c.questId]
  if not base then return end
  local total=0
  for _,id in ipairs(base.r or {}) do
    local delta,why=ns.Gear:Upgrade(id,eq)
    if delta then total=total+math.max(0,delta) elseif why=="pending" then c.gearPending=true end
  end
  local choice=0
  for _,id in ipairs(base.c or {}) do
    local delta,why=ns.Gear:Upgrade(id,eq)
    if delta then choice=math.max(choice,delta) elseif why=="pending" then c.gearPending=true end
  end
  c.gearEstimate=total+choice
end
local function finish(res)
  res.top,res.nextRXP,res.sorted=ns.Rank:Top3(res.candidates)
  local function less(a,b) return ns.Rank:Less(a,b) end
  table.sort(res.turnins,less); table.sort(res.inprogress,less); table.sort(res.dungeons,less)
  if ns.Bundles then ns.Bundles:Build(res) end
end
-- Quest log nearly full: advice-only abandon candidates (never abandons anything).
function A:AbandonHint(res,log)
  local count=#log
  res.logCount=count
  res.abandon=nil
  if count<(ns.db.questLogWarn or 18) then return end
  local list={}
  for _,c in ipairs(res.candidates) do
    if c.kind=="quest" and ns.Quests:InLog(c.questId) and not c.complete and not (c.flags or {}).forgotten then
      local f=c.flags or {}
      local reason,rank
      local meta=ns.AdapterQuestie:GetQuest(c.questId)
      local rc=meta and tonumber(meta.requiredClasses)
      local myBit=ns.Compat.ClassBit()
      if rc and rc>0 and myBit and math.floor(rc/myBit)%2~=1 then reason,rank="非本职业",0
      elseif ns.AdapterQuestie:IsReady() and not meta then reason,rank="Forever 未收录",1
      elseif f.failed then reason,rank="已失败",1
      elseif f.gray then reason,rank="灰色/经验大减",2
      else reason,rank="有效经验低",3 end
      list[#list+1]={key=c.key,questId=c.questId,title=c.title,reason=reason,rank=rank,score=c.score or 0}
    end
  end
  table.sort(list,function(a,b)
    if a.rank~=b.rank then return a.rank<b.rank end
    if a.score~=b.score then return a.score<b.score end
    return a.key<b.key
  end)
  while #list>3 do table.remove(list) end
  local cap=tonumber(MAX_QUESTLOG_QUESTS)
  if not cap or cap<count then cap=nil end
  res.abandon={count=count,max=cap,candidates=list}
end
-- 0.6.1: runs in combat too (Kai). Pure Lua over our own data + read-only APIs;
-- item data requests stay blocked in combat by C.RequestItem.
function A:Rebuild(dirty)
  self.counts.rebuild=self.counts.rebuild+1
  dirty=dirty or {all=true}
  C.BeginItemBatch()
  local log=ns.Quests:ReadLog()
  if dirty.all or dirty.dungeons then ns.Dungeons:Invalidate() end
  ns.Geo:Snapshot()
  local list=ns.Dungeons:Build()
  local eq,eqPending=ns.Gear:EquippedScores()
  local res={level=C.Level(),turnins={},inprogress={},dungeons={},hostileDungeons={},eqPending=eqPending,logSource=ns.Quests.logSource}
  local candidates,byID={},{}
  for _,q in ipairs(log) do
    local c=ns.Quests:Candidate(q.id,ns.Dungeons.questIndex[q.id])
    candidates[#candidates+1]=c; byID[q.id]=c
    local group=q.complete and res.turnins or res.inprogress
    group[#group+1]=c
  end
  local route,guide,step,timing,present=ns.RXPCheck:Scan(ns.Dungeons.questIndex)
  res.rxpGuide,res.rxpStep,res.rxp=guide,step,{}
  for _,c in ipairs(route) do
    local current=byID[c.questId]
    if current then
      current.rxp,current.future,current.routeIndex=true,c.future,c.routeIndex
      current.flags.rxpSkipped=c.flags.rxpSkipped
      current.missed=c.missed
      res.rxp[#res.rxp+1]=current
    else
      candidates[#candidates+1]=c; byID[c.questId]=c; res.rxp[#res.rxp+1]=c
    end
  end
  -- 遗留可交: a ready log quest that the current guide never mentions (any step,
  -- shown or hidden) is a previous guide's leftover. Only when a guide is loaded.
  local guideLoaded=type(present)=="table" and type(timing)=="table"
  for _,c in ipairs(candidates) do
    ns.Quests:ApplyTiming(c,timing and timing[c.questId])
    if guideLoaded and c.stage=="turnin" and ns.Quests:InLog(c.questId) and not present[c.questId] then
      c.flags.legacy=true; ns.Quests:Classify(c)
    end
  end
  for _,d in ipairs(list) do
    if ns.Dungeons:InWindow(d) then
      local ev=ns.Dungeons:Evaluate(d,eq)
      if ev.hostile then res.hostileDungeons[#res.hostileDungeons+1]=ev end
      if not (ev.hostile and ns.db.hideHostileDungeons) then
        res.dungeons[#res.dungeons+1]=ev; candidates[#candidates+1]=ev
      end
    end
  end
  for _,c in ipairs(candidates) do if c.kind=="quest" then questGear(c,eq) end end
  -- 0.6.3 RXP 跳步提示 (toggle rxpSkipHints, default on). Fail soft: an error here only
  -- drops the hints. Quests shown there are not repeated in the 0.6.2 corrections list,
  -- so one step never carries two banners (both come from the same AcceptBlock reason).
  res.rxpSkip=nil
  local covered={}
  if ns.db.rxpSkipHints then
    local ok,h=pcall(ns.RXPCheck.StepHints,ns.RXPCheck)
    ns.RXPCheck.lastError=(not ok) and tostring(h) or nil
    if ok and h and h.ready and h.trusted then res.rxpSkip=h; covered=h.covered or {} end
  end
  -- 0.6.2 RXP corrections: current/upcoming accepts that cannot be taken now.
  res.corrections={}
  local seenC={}
  for _,c in ipairs(res.rxp) do
    local b=c.acceptBlock
    if b and b.kind~="unverified" and not seenC[c.questId] and not covered[c.questId] and not ns.Quests:InLog(c.questId) then
      seenC[c.questId]=true; res.corrections[#res.corrections+1]=c
    end
  end
  table.sort(res.corrections,function(a,b)
    if (a.routeIndex or 0)~=(b.routeIndex or 0) then return (a.routeIndex or 0)<(b.routeIndex or 0) end
    return a.questId<b.questId
  end)
  res.candidates=candidates
  finish(res)
  self:AbandonHint(res,log)
  -- 0.6.2 per-log abandon advice (advice only; abandoning needs a confirmed click).
  local ok,list=pcall(ns.Abandon.Advise,ns.Abandon,res,log)
  res.logAdvice=ok and list or nil
  ns.Abandon.lastError=(not ok) and tostring(list) or nil
  if res.abandon then
    -- One authoritative cleanup classification: unknown/WATCH is never called expendable.
    res.abandon.candidates={}
    for _,adv in ipairs(ok and list or {}) do
      if adv.tier==ns.Abandon.DROP and #res.abandon.candidates<3 then
        res.abandon.candidates[#res.abandon.candidates+1]={questId=adv.questId,title=adv.title,reason=adv.reason}
      end
    end
  end
  if ns.TaskLedger then
    local good,board=pcall(ns.TaskLedger.Build,ns.TaskLedger,log,ok and list or {},res)
    if good then res.taskLedger=board else res.taskLedgerUnknown=true end
  end
  self.result=res; return res
end
-- Geo-only refresh: distances, nearby/urgent/顺路 flags, re-sort and re-slice.
-- No quest-log read, RXP scan, Questie location walk or dungeon evaluation.
function A:Regeo()
  local res=self.result
  if not res then return res end
  self.counts.regeo=self.counts.regeo+1
  ns.Geo:Snapshot()
  for _,c in ipairs(res.candidates or {}) do
    c.distance,c.distanceStatus=ns.Geo:Distance(c.location)
    if c.kind=="quest" then ns.Quests:Classify(c) end
  end
  finish(res)
  return res
end
-- Dirty-kind dispatcher used by ns.Flush.
-- xp (PLAYER_XP_UPDATE): the XP line is read live at render time, so no rebuild.
local LIGHT={geo=true,supplies=true,xp=true}
function A:Update(dirty)
  dirty=dirty or {all=true}
  local full=not self.result
  for kind in pairs(dirty) do if not LIGHT[kind] then full=true end end
  if full then return self:Rebuild(dirty),"rebuild" end
  if dirty.geo then return self:Regeo(),"geo" end
  if dirty.xp then return self.result,"xp" end
  return self.result,"none"
end
function A:TopXP(r)
  local sum,known=0,false
  for _,c in ipairs((r or {}).top or {}) do if c.score then sum=sum+c.score; known=true end end
  return known and sum or nil
end
-- "距 N 级还差 X；前三合计 ≈ Y（Z%）；休息经验 R". Unknown fragments are omitted.
function A:XPLine(r)
  local level=C.Level()
  if level>=60 then return nil end
  local cur=tonumber(C.Call(UnitXP,"player"))
  local max=tonumber(C.Call(UnitXPMax,"player"))
  local rested=tonumber(C.Call(GetXPExhaustion))
  local parts={}
  local remaining=cur and max and max>0 and math.max(0,max-cur) or nil
  if remaining then parts[#parts+1]=("距 %d 级还差 %d"):format(level+1,remaining) end
  local top=self:TopXP(r)
  if top then
    local pct=remaining and remaining>0 and ("（%d%%）"):format(math.floor(top/remaining*100+0.5)) or ""
    parts[#parts+1]=("前三合计 ≈ %d%s"):format(math.floor(top+0.5),pct)
  end
  if rested then parts[#parts+1]=("休息经验 %d"):format(rested) end
  if #parts==0 then return nil end
  return table.concat(parts,"；")
end
function A:PrintSources()
  ns.Print("任务日志：",ns.Quests.logSource or "尚未刷新","；完成状态：",ns.Quests.completionKnown and "批量已知" or "单项探测/未知")
  if ns.Compat.logMissing and #ns.Compat.logMissing>0 then ns.Print("日志缺失能力：",table.concat(ns.Compat.logMissing,",")) end
  for _,a in ipairs(ns.adapters) do
    local ok,p=pcall(a.Probe,a)
    if ok then
      ns.Print(a.name,"版本",p.version,"核对版本",p.testedVersion or "unknown",p.ready and "ready" or (p.loaded and "loading/incompatible" or "absent"),
        p.mode or "",not p.versionMatched and "|cffffff00版本未匹配，需核对|r" or "",
        #p.missing>0 and ("缺失："..table.concat(p.missing,",")) or "",a.lastFailure and "最近读取失败" or "")
    else ns.Print(a.name,"Probe 失败") end
  end
  ns.Print("RXP 翻步实时刷新：",ns.HookStatus and ns.HookStatus() or "未知")
  local pack=ns.Abandon.pack
  if pack then
    ns.Print("RXP 指南包：",tostring(pack.name),pack.isDungeonPack and "（地下城指南）" or "","；已解析 ",pack.parsed," 本，未展开 ",pack.unparsed," 本")
  end
  -- 0.6.3: SetStep availability and the current -> next doable mapping (raw / displayed).
  local h=ns.Advisor.result and ns.Advisor.result.rxpSkip
  local hasSet=type(RXP)=="table" and type(RXP.SetStep)=="function"
  ns.Print("RXP 跳步提示：",ns.db.rxpSkipHints and "开" or "关","；RXP.SetStep ",hasSet and "可用（仅 /nsa rxpskip 或点击按钮时调用）" or "不可用（只提示）",
    h and h.current and ("；当前 原始 "..h.current.raw.." / 显示第 "..h.current.n.." 步") or "",
    h and h.jump and ("；下一可做 原始 "..h.jump.raw.." / 显示第 "..h.jump.n.." 步") or "",
    h and h.chain>0 and ("；连续可跳 "..h.chain.." 步") or "",
    ns.RXPCheck.lastError and "；最近计算失败" or "")
  local api=ns.Abandon:API()
  ns.Print("放弃任务接口：",api.ok and "可用（仅在确认框点击时调用）" or ("不可用，缺 "..table.concat(api.missing,"、")))
  ns.Print("装备估算：",ns.Gear:Source(),"；兜底日期：",ns.Fallback.fetched or "unknown")
  for key in pairs(ns.DungeonKeys.unmapped) do ns.Print("别名未覆盖：",key) end
  for _,d in ipairs(ns.Dungeons.list or {}) do
    local fields={}
    for _,f in ipairs({"range","loot","quests","entrance"}) do fields[#fields+1]=f.."="..(d.src[f] or "缺失") end
    ns.Print(d.key,table.concat(fields," / "),#d.conflicts>0 and "等级来源有冲突" or "")
  end
  if not ns.Dungeons.list then ns.Print("副本别名自检将在首次打开面板时执行。") end
end
