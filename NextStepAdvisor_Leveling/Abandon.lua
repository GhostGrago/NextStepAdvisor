-- 0.6.2 abandon advice + confirm-then-abandon.
-- Advice is computed for every quest-log entry (three tiers, weighted). Abandoning
-- happens ONLY in AB:Execute, whose single caller is the confirm dialog's OnClick
-- (a hardware click, UI.lua). Never from a timer, frame update, event or login. This
-- is the only file of the addon that names the abandon APIs; it schedules nothing.
local _,ns=...
local C=ns.Compat
local AB={rewardCache={},byID={},list=nil}; ns.Abandon=AB
local DROP,KEEP,WATCH="可放弃","保留","看进度"
AB.DROP,AB.KEEP,AB.WATCH=DROP,KEEP,WATCH
AB.MAX_LOG=50
-- Weights (positive = keep, negative = drop). score>=KEEP_AT -> 保留, <=DROP_AT -> 可放弃.
AB.KEEP_AT,AB.DROP_AT=2,-3
-- Rewards: 0 none, 1 items this class cannot use, 2 usable, 3 usable blue+. nil unknown.
function AB:Rewards(id,logIndex)
  local hit=self.rewardCache[id]
  if hit then return hit.rating,hit.best end
  local list=C.QuestRewards(id,logIndex)
  if not list then return nil end
  local rating,best=0,nil
  for _,r in ipairs(list) do
    local v=r.usable and ((r.quality or 1)>=3 and 3 or 2) or 1
    if v>rating or (v==rating and not best) then rating=v; best=r.name end
  end
  -- Rewards are static per quest: cache after the first successful read, so a log
  -- entry is selected at most once (no refresh loop even if selecting fires events).
  self.rewardCache[id]={rating=rating,best=best}
  return rating,best
end
function AB:IsDungeonQuest(id)
  if ns.Dungeons and ns.Dungeons.questIndex and ns.Dungeons.questIndex[id] then return true end
  local tag=C.Call(C_QuestLog and C_QuestLog.GetQuestTagInfo,id)
  return type(tag)=="table" and (tag.tagID==81 or tag.tagID==62) or false
end
local function lowXP(xp,xpMax)
  return xp~=nil and (xp<=200 or (xpMax and xpMax>0 and xp<xpMax*0.05)) or false
end
-- One log entry -> {tier, reason (one Chinese line), factors}.
function AB:Evaluate(q,c,pack,groupIntent,xpMax)
  local id=q.id
  c=c or {flags={}}
  local f=c.flags or {}
  local e={questId=id,title=q.title or c.title or ("任务 "..id),logIndex=q.logIndex,complete=q.complete==true}
  local W={}
  local function add(w,text) W[#W+1]={w=w,text=text} end
  local meta=ns.AdapterQuestie:GetQuest(id)
  if q.failed then add(-6,"任务已失败") end
  if e.complete then add(5,"已完成，交付即得经验") end
  -- Progress / chain (lost work if dropped).
  local done,total=C.QuestProgress(id,q.logIndex)
  local frac=(done and total and total>0) and done/total or nil
  if frac then e.progress={done=done,total=total} end
  if frac and frac>0 and not e.complete then add(1+2*frac,("已做 %d/%d"):format(done,total))
  elseif frac==0 then add(0,"还没有进度") end
  local midChain=false
  if meta then
    for _,p in ipairs(type(meta.preQuestSingle)=="table" and meta.preQuestSingle or {}) do
      if type(p)=="number" and p>0 and ns.Quests:IsDone(p) then midChain=true end
    end
    for _,p in ipairs(type(meta.preQuestGroup)=="table" and meta.preQuestGroup or {}) do
      if type(p)=="number" and p>0 and ns.Quests:IsDone(p) then midChain=true end
    end
  end
  e.midChain=midChain
  if midChain then add(2,"任务链中段（前置已做）")
  else
    local nxt=tonumber(ns.AdapterQuestie:Field(id,"nextQuestInChain"))
    if nxt and nxt>0 then add(1,"链首，后面还有任务") end
  end
  -- Re-acceptability.
  local npc,kind=ns.AdapterQuestie:StartNPC(id)
  e.npc=npc
  if kind=="item" then add(3,"由物品开始，放弃后难以重接")
  elseif kind then add(0,"可到 "..(npc or "原接取处").." 重接") end
  -- Rewards (usable by the player's class counts as better).
  local rating,best=self:Rewards(id,q.logIndex)
  e.reward=rating
  local who=C.ClassName()
  if rating==3 then add(3,"奖励"..who.."可用（"..tostring(best or "蓝装").."）")
  elseif rating==2 then add(2,"奖励"..who.."可用"..(best and ("（"..best.."）") or ""))
  elseif rating==1 then add(0,"奖励"..who.."用不上")
  elseif rating==0 then add(-1,"没有物品奖励") end
  -- XP and colour vs level.
  local xp=tonumber(c.xp)
  if f.gray then add(-2,"灰色/经验大减") end
  if lowXP(xp,xpMax) then add(-1,("剩余经验低（约 %d）"):format(xp))
  elseif xp and not f.gray and xp>=(ns.db.highValueXP or 1500) then add(2,("经验高（约 %d）"):format(xp)) end
  -- Will the loaded RXP pack (current guide ahead, or a later chapter) use it?
  if pack then
    local use=pack.laterUse[id]
    if use then add(6,"RXP 包后面还要用（"..use.."）")
    elseif pack.complete then add(-2,"RXP 包后续不再用到")
    else add(0,"RXP 包有 "..pack.unparsed.." 本未展开，无法确认后续") end
    if pack.optAbandon[id] then add(-1,"指南标了可选放弃")
    elseif pack.abandon[id] then add(-1,"指南自己会放弃它") end
  else
    add(0,"未加载 RXP 指南，无法判断后续")
  end
  -- Group / dungeon.
  local dungeon=self:IsDungeonQuest(id)
  e.dungeon=dungeon
  if dungeon and groupIntent then add(2,"副本任务，可能组队")
  elseif c.groupRequired and not dungeon then
    if groupIntent then add(0,"精英/组队任务") else add(-1,"精英/组队任务，且不打算组队") end
  end
  local score=0
  for _,x in ipairs(W) do score=score+x.w end
  local tier=score>=AB.KEEP_AT and KEEP or (score<=AB.DROP_AT and DROP or WATCH)
  local override
  -- Lost work is never a silent drop: progress / mid-chain / item start -> 看进度.
  if tier==DROP and ((frac and frac>0) or midChain or e.complete or kind=="item") then
    tier=WATCH; override="有进度或在链中段，不建议直接放弃"
  end
  -- Kai: dungeon quests in his RXP dungeon pack stay 保留, unless the pack has an
  -- #optional .abandon for that ID AND he has no group intent.
  if dungeon and pack and pack.isDungeonPack and pack.present[id] then
    if pack.optAbandon[id] and not groupIntent then
      tier=((frac and frac>0) or e.complete) and WATCH or DROP
      override="地下城指南标了可选放弃，且设置为不打算组队"
    else
      tier=KEEP
      override=groupIntent and "副本任务在地下城指南里，可能组队，默认保留" or "副本任务在地下城指南里，指南没有可选放弃，默认保留"
    end
  end
  -- Missing metadata / XP or an incomplete/untrusted pack is not proof of low value.
  -- A logged quest is not called a broken chain just because base prerequisites disagree.
  if tier==DROP and not q.failed and (not meta or xp==nil or not pack or not pack.complete or pack.trusted==false) then
    tier=WATCH; override="清理证据未齐（任务资料、经验或 RXP 后续），先核实"
  end
  -- 0.6.10: an offline Claude check (ExternalAdvice.lua) overrides the tier for this
  -- character. Advice only; abandoning still needs the manual tick + confirm click.
  local ext=ns.ExternalAdvice and ns.ExternalAdvice:For(id) or nil
  if ext then tier=ext.tier; e.external=ext end
  e.xp,e.xpSource=xp,c.xpSource
  e.rxpFutureKnown=pack and pack.complete==true and pack.trusted~=false or false
  e.rxpFutureUse=pack and pack.laterUse[id]~=nil or false
  e.tier,e.score,e.factors=tier,score,W
  e.reason=ext and ("Claude 核对（"..ext.stamp.."）："..ext.reason) or self:Reason(tier,W,override)
  e.hint=npc and ("可到 NPC "..npc.." 重新接") or nil
  return e
end
-- One line: strongest factors in the direction of the tier.
function AB:Reason(tier,W,override)
  local pos,neg,neutral={},{},{}
  for _,x in ipairs(W) do
    if x.w>0 then pos[#pos+1]=x elseif x.w<0 then neg[#neg+1]=x else neutral[#neutral+1]=x end
  end
  table.sort(pos,function(a,b) if a.w~=b.w then return a.w>b.w end; return a.text<b.text end)
  table.sort(neg,function(a,b) if a.w~=b.w then return a.w<b.w end; return a.text<b.text end)
  local parts={}
  if tier==KEEP then
    for i=1,math.min(2,#pos) do parts[#parts+1]=pos[i].text end
    if #parts==0 then parts[1]="综合判断保留" end
  elseif tier==DROP then
    for i=1,math.min(3,#neg) do parts[#parts+1]=neg[i].text end
    for _,x in ipairs(neutral) do if x.text:find("重接",1,true) or x.text:find("没有进度",1,true) then parts[#parts+1]=x.text end end
    if #parts==0 then parts[1]="综合判断可放弃" end
  else
    if pos[1] then parts[#parts+1]=pos[1].text end
    if neg[1] then parts[#parts+1]=(pos[1] and "但" or "")..neg[1].text end
    if #parts==0 then parts[1]="信号不一，看进度再定" end
  end
  local text=table.concat(parts,"，")
  if override then text=override.."："..text end
  return (text:gsub("[\r\n]+"," "))
end
function AB:Advise(res,log)
  local byC={}
  for _,c in ipairs((res and res.candidates) or {}) do
    if c.kind=="quest" and c.questId and not byC[c.questId] then byC[c.questId]=c end
  end
  local pack=ns.AdapterRXP.Pack and ns.AdapterRXP:Pack() or nil
  local groupIntent=not (ns.db and ns.db.groupIntent==false)
  local xpMax=tonumber(C.Call(UnitXPMax,"player"))
  local out,byID={},{}
  for _,q in ipairs(log or {}) do
    if type(q)=="table" and tonumber(q.id) then
      local e=self:Evaluate(q,byC[q.id],pack,groupIntent,xpMax)
      out[#out+1]=e; byID[q.id]=e
    end
  end
  self.list,self.byID,self.pack=out,byID,pack
  return out
end
function AB:Counts()
  local n={[DROP]=0,[KEEP]=0,[WATCH]=0}
  for _,e in ipairs(self.list or {}) do n[e.tier]=(n[e.tier] or 0)+1 end
  return n
end
-- Abandon API on this client (1.60 TOC 16001). RXPGuides QuestLog.lua:499-517 and
-- Questie QuestieCompat.lua:1117-1178 use the same select -> SetAbandonQuest ->
-- AbandonQuest sequence (global first, then C_QuestLog).
function AB:API()
  local cq=C_QuestLog or {}
  local api={}
  api.set=(type(SetAbandonQuest)=="function" and SetAbandonQuest) or (type(cq.SetAbandonQuest)=="function" and cq.SetAbandonQuest) or nil
  api.drop=(type(AbandonQuest)=="function" and AbandonQuest) or (type(cq.AbandonQuest)=="function" and cq.AbandonQuest) or nil
  api.selQ=type(cq.SetSelectedQuest)=="function" and cq.SetSelectedQuest or nil
  api.selI=type(SelectQuestLogEntry)=="function" and SelectQuestLogEntry or nil
  api.missing={}
  if not api.set then api.missing[#api.missing+1]="SetAbandonQuest" end
  if not api.drop then api.missing[#api.missing+1]="AbandonQuest" end
  -- Without a way to select the entry, SetAbandonQuest would target whatever is selected.
  if not (api.selQ or api.selI) then api.missing[#api.missing+1]="SelectQuestLogEntry" end
  api.ok=#api.missing==0
  return api
end
-- Current log index/title of a quest ID, read fresh from the client log.
function AB:Resolve(id)
  local list=C.ReadQuestLog()
  for _,q in ipairs(list) do if q.id==id then return q.logIndex,q.title end end
  return nil,nil
end
function AB:Logged()
  local out={}
  for _,e in ipairs(type(ns.db and ns.db.abandonLog)=="table" and ns.db.abandonLog or {}) do
    if type(e)=="table" and tonumber(e.questId) then out[tonumber(e.questId)]=e end
  end
  return out
end
-- Our own SavedVariables only (NextStepAdvisorDB.abandonLog).
function AB:Record(item)
  local log=ns.db.abandonLog
  if type(log)~="table" then log={}; ns.db.abandonLog=log end
  local npc=item.npc or (ns.AdapterQuestie:StartNPC(item.questId))
  local stamp=(type(time)=="function" and tonumber(time())) or math.floor(C.Now())
  log[#log+1]={questId=item.questId,title=tostring(item.title or ""),time=stamp,tier=item.tier,reason=item.reason,npc=npc,
    hint=npc and ("可到 NPC "..npc.." 重新接") or "重新接取 NPC 未知"}
  while #log>AB.MAX_LOG do table.remove(log,1) end
  return log[#log]
end
-- Abandon the confirmed list, one quest at a time, synchronously inside the caller's
-- hardware click. Each quest's log index is re-resolved by questID right before it is
-- abandoned; a vanished/renamed entry or a failing call is skipped, the rest continue.
function AB:Execute(list)
  local result={done={},skipped={}}
  if C.Combat() then
    result.refused="combat"; ns.Print("战斗中不能放弃任务，请脱战后再试；没有放弃任何任务。")
    return result
  end
  local api=self:API()
  if not api.ok then
    result.refused="api"; ns.Print("此客户端缺少放弃任务接口（"..table.concat(api.missing,"、").."），没有放弃任何任务。")
    return result
  end
  for _,item in ipairs(type(list)=="table" and list or {}) do
    local id=type(item)=="table" and tonumber(item.questId)
    local why
    local index,title
    if not id then why="没有任务 ID"
    else
      index,title=self:Resolve(id)
      if not index then why="已不在任务日志"
      elseif item.title and title~=item.title then why="日志中的任务名已变化"
      else
        local ok,err=pcall(function()
          if api.selQ then api.selQ(id) else api.selI(index) end
          api.set()
          -- When the client can name the abandon target, it must be this quest.
          local target=type(GetAbandonQuestName)=="function" and GetAbandonQuestName() or nil
          if type(target)=="string" and target~="" and target~=title then error("放弃目标不符："..target) end
          api.drop()
        end)
        if not ok then why="调用失败："..tostring(err) end
      end
    end
    if why then
      result.skipped[#result.skipped+1]={questId=id,title=type(item)=="table" and item.title or nil,why=why}
    else
      self:Record(item); result.done[#result.done+1]=item
      if ns.MarkDirty then ns.MarkDirty("quests") end
    end
  end
  local names={}
  for _,x in ipairs(result.done) do names[#names+1]=tostring(x.title).."（"..tostring(x.questId).."）" end
  ns.Print("已放弃 "..#result.done.." 个任务"..(#names>0 and ("："..table.concat(names,"、")) or "")..
    (#result.skipped>0 and ("；跳过 "..#result.skipped.." 个") or ""))
  for _,s in ipairs(result.skipped) do ns.Print("跳过：",tostring(s.title or s.questId),"—",s.why) end
  return result
end
