local _,ns=...
local C=ns.Compat
local Q={}; ns.Quests=Q
function Q:ReadLog()
  local list,source=C.ReadQuestLog()
  self.logSource=source; self.logIndex={}
  self.completed,self.completionKnown=C.CompletedSet()
  for _,q in ipairs(list) do self.logIndex[q.id]=q end
  return list
end
function Q:IsDone(id) return C.IsQuestCompleted(id,self.completed) end
function Q:InLog(id,log)
  if not log then return self.logIndex and self.logIndex[id] end
  for _,q in ipairs(log) do if q.id==id then return q end end
end
function Q:Decay(ql)
  if not tonumber(ql) or ql<=0 then return 1,false end
  local d=C.Level()-ql
  -- Approximation only: Forever server reward formula needs in-game confirmation.
  return d<=5 and 1 or math.max(0.1,1-(d-5)*0.2),d>5
end
function Q:XP(id,q,active)
  if active and ns.db.nativeQuestXP~=false then
    local e=self.logIndex and self.logIndex[id]
    local xp=C.QuestLogXP(id,e and e.logIndex)
    if xp then return xp,"游戏任务日志",false end
  end
  local xp=ns.AdapterQuestie:GetXP(id)
  if xp then return xp,"Questie",false end
  if q and tonumber(q.xp) and q.xp>0 then
    return q.xp*self:Decay(q.ql or q.questLevel),(q.src and q.src.xp) or q.source or "Fallback",true
  end
  return nil,"unknown",false
end
local function contains(mask,bit)
  if not mask or mask==0 then return true end
  return math.floor(mask/bit)%2==1
end
local hunterNames={Hunter=true,HUNTER=true,["猎人"]=true}
function Q:Prerequisites(single,group)
  local unknown=false
  if type(single)=="table" and #single>0 then
    local any=false
    for _,id in ipairs(single) do
      if type(id)=="number" then local done=self:IsDone(id); if done then any=true elseif done==nil then unknown=true end end
    end
    if not any then if unknown then return nil end; return false end
  end
  for _,id in ipairs(type(group)=="table" and group or {}) do
    if type(id)=="number" then
      local done=self:IsDone(id)
      if not done and id>0 then
        -- Positive AND prerequisites permit a completed mutually exclusive alternative.
        for _,alt in ipairs(ns.AdapterQuestie:Field(id,"exclusiveTo") or {}) do if self:IsDone(alt) then done=true end end
      end
      if done==false then return false elseif done==nil then unknown=true end
    end
  end
  if unknown then return nil end
  return true
end
-- 0.6.2: prerequisites that are definitely not done (unknown completion is never a
-- claim). preQuestSingle = any one of; preQuestGroup = all of (positive IDs only).
function Q:MissingPrereqs(meta)
  local out={}
  if type(meta)~="table" then return out end
  local single=meta.preQuestSingle
  if type(single)=="table" and #single>0 then
    local any,unknown,open=false,false,{}
    for _,pid in ipairs(single) do
      if type(pid)=="number" and pid>0 then
        local d=self:IsDone(pid)
        if d then any=true elseif d==nil then unknown=true else open[#open+1]=pid end
      end
    end
    if not any and not unknown and #open>0 then
      local pick
      for _,pid in ipairs(open) do if not pick and self:InLog(pid) then pick=pid end end
      out[#out+1]={id=pick or open[1],active=pick~=nil,anyOf=#open>1 and open or nil}
    end
  end
  for _,pid in ipairs(type(meta.preQuestGroup)=="table" and meta.preQuestGroup or {}) do
    if type(pid)=="number" and pid>0 then
      local d=self:IsDone(pid)
      if d==false then
        for _,alt in ipairs(ns.AdapterQuestie:Field(pid,"exclusiveTo") or {}) do if self:IsDone(alt) then d=true end end
      end
      if d==false then out[#out+1]={id=pid,active=self:InLog(pid)~=nil} end
    end
  end
  return out
end
-- First not-yet-done ancestor of a chain (where the player actually has to start).
function Q:ChainRoot(id,depth)
  depth=depth or 6
  if depth<=0 then return id end
  local meta=ns.AdapterQuestie:GetQuest(id)
  if not meta then return id end
  for _,x in ipairs(self:MissingPrereqs(meta)) do
    if not x.active then return self:ChainRoot(x.id,depth-1) end
  end
  return id
end
local function questName(id) return ns.AdapterQuestie:Field(id,"name") or ("任务 "..tostring(id)) end
-- 0.6.2 RXP correction: why an RXP accept step cannot be accepted right now.
-- Computed at runtime from Questie (Completao exposes no level/prerequisite field).
-- kind: level / prereq / reaccept / prereqActive; "unverified" never claims a block.
function Q:AcceptBlock(id,journey)
  if self:InLog(id) or self:IsDone(id) then return nil end
  if not ns.AdapterQuestie:IsReady() then
    return {kind="unverified",tag="资格未核实",detail="Questie 未就绪，暂不判断能否接取"}
  end
  local meta=ns.AdapterQuestie:GetQuest(id)
  if not meta then return {kind="unverified",tag="资格未核实",detail="Questie 无此任务数据，暂不判断能否接取"} end
  local L=C.Level()
  local need=tonumber(meta.requiredLevel)
  if need and need>L then
    return {kind="level",tag="等级不足",requiredLevel=need,
      detail=("需要 %d 级（当前 %d）；RXP 没有等级门槛，%d 级后再接"):format(need,L,need)}
  end
  local missing=self:MissingPrereqs(meta)
  if #missing==0 then return nil end
  journey=journey or ns.AdapterQuestie:LastJourneyEvent()
  local logged=ns.Abandon and ns.Abandon:Logged() or {}
  local pick
  for _,x in ipairs(missing) do
    x.abandoned=not x.active and (journey[x.id]=="Abandon" or logged[x.id]~=nil)
    if x.abandoned and not pick then pick=x end
  end
  if not pick then for _,x in ipairs(missing) do if not x.active and not pick then pick=x end end end
  pick=pick or missing[1]
  local pname=questName(pick.id)
  local npc=ns.AdapterQuestie:StartNPC(pick.id)
  if not npc and logged[pick.id] then npc=logged[pick.id].npc end
  if pick.active then
    return {kind="prereqActive",tag="前置未交",prereq=pick.id,
      detail="先完成并交付前置「"..pname.."」("..pick.id..")，它已在任务日志里"}
  end
  if pick.abandoned then
    return {kind="reaccept",tag="需重接前置",prereq=pick.id,npc=npc,
      detail="前置「"..pname.."」("..pick.id..")之前放弃过，需重新接取"..(npc and ("：到 "..npc.." 处重接") or "（接取 NPC 未知）")}
  end
  local detail="缺前置「"..pname.."」("..pick.id..")：未完成，也不在任务日志"
  local root=self:ChainRoot(pick.id)
  if root and root~=pick.id then
    local rnpc=ns.AdapterQuestie:StartNPC(root)
    detail=detail.."；该链从「"..questName(root).."」("..root..")开始"..(rnpc and ("，NPC "..rnpc) or "")
  elseif npc then
    detail=detail.."；在 "..npc.." 处接"
  end
  return {kind="prereq",tag="缺前置",prereq=pick.id,root=root,npc=npc,detail=detail}
end
-- 0.6.3 RXP 跳步提示: can this character do one accept / turnin / complete element of an
-- RXP step right now? nil = doable (or nothing to say). Otherwise {kind,tag,detail,skip}.
-- skip=true means "cannot do it now, can step past it"; level blocks are skip-for-now
-- (later=true) and disappear at the required level. Never claims a block it cannot verify.
--   pending: an earlier, doable accept of the same quest lies between here and the current step.
--   blockedAccept: the hint of an earlier, blocked accept of the same quest (for the reason).
Q.LEVEL_TAG="等级不足·%d级可接"
function Q:StepBlock(id,tag,pending,blockedAccept,journey)
  if self:InLog(id) then return nil end
  local label="「"..questName(id).."」("..id..")"
  local done=self:IsDone(id)
  if done then
    return {kind="done",skip=true,tag="跳过·已交过",detail=label.."已完成/已交过，这一步不用再做"}
  end
  if tag=="accept" then
    local base=ns.Dungeons and ns.Dungeons.questIndex and ns.Dungeons.questIndex[id]
    local _,flags=self:Eligibility(id,base)
    if type(flags)=="table" and (flags.otherClass or flags.faction) then
      return {kind="class",skip=true,tag="职业/阵营不符",
        detail=label..(flags.otherClass and "限其他职业" or "限其他阵营/种族").."，当前角色接不了"}
    end
    local b=self:AcceptBlock(id,journey)
    if not b then return nil end
    if b.kind=="unverified" then return {kind="unverified",skip=false,tag="资格未核实",detail=b.detail} end
    if b.kind=="level" then
      local need=b.requiredLevel
      return {kind="level",skip=true,later=true,requiredLevel=need,tag=Q.LEVEL_TAG:format(need),
        detail=("需要 %d 级（当前 %d）；先跳过，%d 级后回来接"):format(need,C.Level(),need)}
    end
    if b.kind=="prereqActive" then return {kind="prereqActive",skip=false,tag="前置未交",detail=b.detail} end
    -- prereq / reaccept: a prerequisite is neither done nor in the log.
    return {kind="prereq",skip=true,tag="跳过·缺前置",detail=b.detail,prereq=b.prereq}
  end
  if pending then return nil end
  if done==nil then
    return {kind="unverified",skip=false,tag="资格未核实",detail="无法确认"..label.."是否已完成，暂不判断"}
  end
  local why=type(blockedAccept)=="table" and blockedAccept.detail
  return {kind="noquest",skip=true,tag="跳过·没有此任务",
    detail=label.."不在任务日志，也没完成"..(tag=="turnin" and "，交不了" or "，打怪/拾取不算数")..
      (why and ("；接取也做不了："..why) or "")}
end
function Q:Eligibility(id,base,active)
  local q=ns.AdapterQuestie:GetQuest(id); local b=base or {}; local flags={}
  if active then if active.failed then flags.failed=true; return false,flags,q end; return true,flags,q end
  if self:IsDone(id) then flags.done=true; return false,flags,q end
  local fac=UnitFactionGroup and UnitFactionGroup("player")
  local side=tostring(b.side or ""):lower()
  if side~="" and side~="both" and side~="neutral" and side~=(fac=="Horde" and "h" or "a") then flags.faction=true end
  local rc=q and q.requiredClasses
  if rc and not contains(rc,4) then flags.otherClass=true end
  if type(b.className)=="string" and b.className~="" then
    local yes=false
    for token in b.className:gsub("、","/"):gmatch("[^/,%s]+") do
      if hunterNames[token] or token:lower()=="hunter" then yes=true end
    end
    if not yes then flags.otherClass=true end
  end
  if type(b.classes)=="table" and #b.classes>0 then
    local yes=false; for _,cls in ipairs(b.classes) do if hunterNames[cls] or tonumber(cls)==3 then yes=true end end
    if not yes then flags.otherClass=true end
  end
  local races=q and tonumber(q.requiredRaces)
  if races and races>0 and UnitRace then
    local _,_,rid=C.Call(UnitRace,"player")
    if rid and not contains(races,2^(rid-1)) then flags.faction=true end
  end
  local ml=tonumber(q and q.requiredLevel) or tonumber(b.ml)
  if ml and ml>C.Level() then flags.levelLow=true end
  local pre=self:Prerequisites(q and q.preQuestSingle or b.preQuestSingle,q and q.preQuestGroup or b.preQuestGroup)
  if pre==false then flags.prereq=true elseif pre==nil then flags.unverified=true end
  if q then
    for _,alt in ipairs(q.exclusiveTo or {}) do
      if self:IsDone(alt) or self:InLog(alt) then flags.exclusive=true end
    end
  end
  local blocked=flags.done or flags.failed or flags.otherClass or flags.faction or flags.levelLow or flags.prereq or flags.exclusive
  if blocked then return false,flags,q end
  -- No Questie metadata: a fallback minimum level alone does not establish eligibility.
  if not q or pre==nil then flags.unverified=true; return nil,flags,q end
  local doable=ns.AdapterQuestie:IsDoable(id)
  if doable~=true then flags.unverified=true; return nil,flags,q end
  return true,flags,q
end
function Q:Candidate(id,base,route)
  local active=self:InLog(id); local b=base or {}
  local allowed,flags,meta=self:Eligibility(id,b,active)
  if active and active.statusUnknown then flags.statusUnknown=true end
  if route and not active and route.shown~=true then flags.hidden=true; allowed=false end
  if not active and not meta and not next(b) then
    if ns.AdapterQuestie:IsReady() then flags.missing=true; allowed=false else flags.unverified=true end
  end
  local action=active and (active.complete and "turnin" or "complete") or "accept"
  -- A future turnin/complete without an accept in the route window is not immediately executable.
  if route and not active and route.tag~="accept" then flags.notAccepted=true; allowed=false end
  local xp,source,approx=self:XP(id,b,active)
  local level=tonumber(active and active.level) or tonumber(meta and meta.questLevel) or tonumber(b.ql)
  if level and level<=0 then level=nil end
  local _,gray=self:Decay(level)
  flags.gray=gray or nil; flags.urgent=(level and C.Level()>=level+5) or nil
  flags.xpUnknown=not xp or nil
  local tag=C.Call(C_QuestLog and C_QuestLog.GetQuestTagInfo,id)
  local grouped=active and (active.elite or active.group>1) or
    (type(tag)=="table" and (tag.isElite or tag.tagID==1 or tag.tagID==81 or tag.tagID==62)) or b.elite
  local c={key="q:"..id,kind="quest",questId=id,id=id,title=active and active.title or (meta and meta.name) or b.n or ("任务 "..id),
    action=action,stage=active and (active.complete and "turnin" or "progress") or "accept",complete=active and active.complete,
    level=level,groupRequired=grouped==true,flags=flags,eligible=allowed==true or (route and allowed==nil and not flags.missing),
    xp=xp,xpSource=source,xpApprox=approx,rawXP=xp,routeIndex=route and route.index,rxp=route~=nil,
    source=b.source,provenanceDF=b.source=="DungeonsForever"}
  -- An accept element is not the destination for an already logged quest.
  c.location=route and route.tag==action and route.location or ns.AdapterQuestie:Location(id,action)
  if not c.location and (action=="accept" or action=="turnin") then
    local loc=action=="accept" and b.st or b.fi
    if loc then c.location=ns.Geo:FromMap(loc.map,loc.x,loc.y) end
  end
  c.distance,c.distanceStatus=ns.Geo:Distance(c.location)
  return c
end
-- Projected player level at RXP's planned hand-in: the player keeps the same lead
-- over the guide's .xp targets (planned *player* level, never quest XP).
function Q:Projected(t)
  if type(t)~="table" then return nil end
  local plan=(t.turninIndex and t.turninLevel) or t.completeLevel
  if not plan or not t.currentLevel then return nil end
  local L=C.Level()
  return math.max(L,L+(plan-t.currentLevel))
end
local function zoneKey(z)
  if type(z)~="string" or z=="" then return nil end
  return (ns.Routes and ns.Routes:Zone(z)) or z
end
-- 顺路: hand-in NPC zone equals a zone among the next N RXP steps.
function Q:OnRoute(c,zones)
  zones=zones or (ns.AdapterRXP and ns.AdapterRXP.nearZones)
  local p=c.location
  local key=zoneKey(p and p.zone or c.zone)
  if not key or type(zones)~="table" then return false end
  for z in pairs(zones) do if zoneKey(z)==key then return true end end
  return false
end
-- Cheap position-dependent classification; also used by geo-only refreshes.
function Q:Classify(c)
  local f=c.flags
  f.nearby=c.stage=="turnin" and c.distance~=nil and c.distance<=ns.db.nearbyYards or nil
  c.urgentTurnin=(c.stage=="turnin" and (f.forgotten or f.urgent or f.gray or f.nearby or c.routeNearby or f.decayBeforeTurnin)) and true or false
  c.legacyTurnin=(c.stage=="turnin" and f.legacy and not f.forgotten) and true or false
  f.onRoute=(c.stage=="turnin" and not f.forgotten and self:OnRoute(c)) or nil
end
function Q:ApplyTiming(c,timing,routeLevel)
  local f=c.flags
  for _,key in ipairs({"forgotten","plannedAhead","timingUnknown","aheadOfRoute","earlyDo","decayBeforeTurnin","nearby","onRoute"}) do f[key]=nil end
  c.turninDelta,c.routeNearby,c.projectedLevel=nil,nil,nil
  c.timing=timing
  local t=timing or {}
  c.acceptIndex,c.completeIndex,c.turninIndex=t.acceptIndex,t.completeIndex,t.turninIndex
  -- Prefer the actual hand-in over the objective-complete step: a route may
  -- complete objectives now but intentionally batch the hand-in after a loop.
  local finish=t.turninIndex or t.completeIndex
  c.plannedLevel=(c.action=="accept" and t.acceptLevel) or t.turninLevel or t.completeLevel or routeLevel
  if t.known and finish then
    c.turninDelta=finish-t.currentStep
    f.forgotten=self:InLog(c.questId) and c.turninDelta<0 or nil
    f.plannedAhead=self:InLog(c.questId) and c.turninDelta>ns.db.rxpNearSteps or nil
    c.routeNearby=c.turninDelta>=0 and c.turninDelta<=ns.db.rxpNearSteps
  else
    f.timingUnknown=self:InLog(c.questId)~=nil or c.rxp or timing~=nil or nil
  end
  if t.known and c.plannedLevel and C.Level()>c.plannedLevel then
    f.aheadOfRoute=true
    f.earlyDo=c.eligible and not f.forgotten and
      ((c.action=="accept" and t.acceptIndex and t.acceptIndex>=t.currentStep) or
       (c.action~="accept" and finish and finish>=t.currentStep)) or nil
  end
  -- Kai 0.6.0: if waiting for RXP's planned hand-in would cross the +5 decay
  -- threshold, the quest becomes urgent now (Classify -> urgentTurnin).
  if t.known and finish and finish>=t.currentStep and c.level then
    local projected=self:Projected(t)
    c.projectedLevel=projected
    if projected and C.Level()<c.level+5 and projected>=c.level+5 then f.decayBeforeTurnin=true end
  end
  if self:InLog(c.questId) then
    local loc=t.turninLocation or (not t.turninIndex and t.completeLocation)
    local finishLocation=ns.AdapterQuestie:Location(c.questId,"turnin")
    c.location=ns.Copy(loc or finishLocation or c.location)
    -- Supplement a coordinate-only RXP destination with Questie labels only
    -- when they describe the same nearby world point, not a different NPC.
    if loc and finishLocation and loc.instance==finishLocation.instance and
      type(loc.x)=="number" and type(loc.y)=="number" and type(finishLocation.x)=="number" and type(finishLocation.y)=="number" and
      (loc.x-finishLocation.x)^2+(loc.y-finishLocation.y)^2<=100^2 then
      c.location.npc=c.location.npc or finishLocation.npc
      c.location.zone=c.location.zone or finishLocation.zone
      c.location.map=c.location.map or finishLocation.map
    end
    c.distance,c.distanceStatus=ns.Geo:Distance(c.location)
  end
  self:Classify(c)
end
