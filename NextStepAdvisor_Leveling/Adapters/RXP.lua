local _,ns=...
local C=ns.Compat
local A={name="RXPGuides",testedVersion="4.11.36"}; ns.AdapterRXP=A
function A:IsReady() return type(RXP)=="table" and type(RXP.currentGuide)=="table" and type(RXP.currentGuide.steps)=="table" end
C.Adapter(A,"RXP",{"currentGuide.steps","IsStepShown"})
function A:Revision()
  local g=type(RXP)=="table" and RXP.currentGuide
  local skips=0
  for k,v in pairs((RXPCData and RXPCData.stepSkip) or {}) do if v then skips=skips+(tonumber(k) or 0)+1 end end
  return tostring(g)..":"..tostring(type(g)=="table" and g.key)..":"..tostring(type(g)=="table" and g.steps and #g.steps)..":"..
    tostring(RXPCData and RXPCData.currentStep)..":"..tostring(RXPCData and RXPCData.currentStepId)..":"..skips
end
-- .xp is a player-level target, never a quest reward. Parsed xp elements use
-- level; accept a level prefix such as "35+1000", but not an XP amount.
local function targetLevel(value)
  local n=tonumber(value) or (type(value)=="string" and tonumber(value:match("^%s*(%d+)")))
  if n and n>=1 and n<=60 then return math.floor(n) end
end
local function intendedLevel(s,fallback)
  local lv=targetLevel(s.xp)
  if not lv then
    for _,e in ipairs(s.elements or {}) do
      if e.tag=="xp" then lv=targetLevel(e.level or e.xp); if lv then break end end
    end
  end
  return lv or fallback
end
function A:Invalidate() self.probe=nil; self.cache=nil; self.packCache=nil end
-- Current step index, same rules as ScanRaw: trust currentStepId over the raw index.
local function resolveCurrent(steps,data)
  local current=type(data.currentStep)=="table" and data.currentStep.index or data.currentStep
  local cur=tonumber(current) or 1
  local trusted=tonumber(current)~=nil and cur>=1 and cur<=#steps and cur==math.floor(cur)
  if data.currentStepId then
    if steps[cur] and steps[cur].stepId==data.currentStepId then trusted=true
    else
      trusted=false
      for i,s in ipairs(steps) do if s.stepId==data.currentStepId then cur=i; trusted=true; break end end
    end
  end
  return math.max(1,math.min(math.max(#steps,1),cur)),trusted
end
A.ResolveCurrent=resolveCurrent
-- 0.6.3: same shown rule as ScanRaw: IsStepShown(step, guide, "PhaseCheck") plus our
-- own phase-range check. Only true counts as shown (unknown = not shown, fail soft).
function A:StepShown(s,g)
  local shown=C.Call(RXP.IsStepShown,s,g,"PhaseCheck")
  if s.phase then
    local phase=tonumber(RXP.settings and RXP.settings.profile and RXP.settings.profile.phase) or 5
    local lo,hi=tostring(s.phase):match("(%d+)%-(%d+)")
    lo=tonumber(lo) or tonumber(s.phase); hi=tonumber(hi) or 65535
    if not lo or phase<lo or phase>hi then shown=false end
  end
  return shown==true
end
-- 0.6.3: the step number Kai reads in the RXP window. RXP paints step.index, which it
-- sets to the position in the processed currentGuide.steps (GuideWindow.lua:1975;
-- painted at :1068 "Step %d" / :2085 list / :3345 v2). Fallback: the raw position.
function A.DisplayNumber(s,i)
  return (type(s)=="table" and tonumber(s.index)) or i
end
-- Rows/timing are cached while the guide revision, current step and scan settings
-- are unchanged. Returned tables are shared read-only snapshots.
function A:CacheKey()
  local db=ns.db or {}
  return self:Revision()..":"..tostring(RXP.IsStepShown)..":"..tostring(RXP.settings and RXP.settings.profile and RXP.settings.profile.phase)..
    ":"..tostring(db.rxpLookahead)..":"..tostring(db.rxpLookbehind)..":"..tostring(db.rxpRawScanLimit)..":"..tostring(db.onRouteSteps)
end
local function zoneOfStep(s,e)
  local z=(e and (e.zone or e.mapName)) or s.zone
  return type(z)=="string" and z~="" and z or nil
end
function A:Scan()
  if not self:IsReady() then self.present,self.nearZones={},{}; return {},"RXP 未加载或没有当前指南" end
  local key=self:CacheKey()
  local hit=self.cache
  if hit and hit.key==key then
    self.present,self.nearZones=hit.present,hit.nearZones
    return hit.out,hit.title,hit.cur,hit.timing,hit.present,hit.nearZones
  end
  self.scanCount=(self.scanCount or 0)+1
  local out,title,cur,timing,present,nearZones=self:ScanRaw()
  self.cache={key=key,out=out,title=title,cur=cur,timing=timing,present=present,nearZones=nearZones}
  self.present,self.nearZones=present,nearZones
  return out,title,cur,timing,present,nearZones
end
function A:ScanRaw()
  local g=RXP.currentGuide; local steps=g.steps; local data=RXPCData or {}
  self.lastFailure=nil
  local current=type(data.currentStep)=="table" and data.currentStep.index or data.currentStep
  local cur=tonumber(current) or 1
  local trusted=tonumber(current)~=nil and cur>=1 and cur<=#steps and cur==math.floor(cur)
  if data.currentStepId then
    if steps[cur] and steps[cur].stepId==data.currentStepId then trusted=true
    else
      trusted=false
      for i,s in ipairs(steps) do if s.stepId==data.currentStepId then cur=i; trusted=true; break end end
    end
  end
  if not trusted then self.lastFailure="步骤 ID/索引未知或不匹配，暂停历史/跳过判定" end
  cur=math.max(1,math.min(#steps,cur)); local out,timing={},{}; local forward=0
  -- present: every quest referenced anywhere in the current guide (shown or not),
  -- used to tell a previous guide's leftover hand-in (遗留可交) from this guide's.
  local present,nearZones,nearCount,curLevel={},{},0,nil
  local nearN=math.max(0,math.floor(tonumber(ns.db and ns.db.onRouteSteps) or 3))
  local title=g.displayName or g.name or "RXP"
  local lo=title:gsub("–","-"):match("(%d+)%s*%-%s*%d+")
  local fallback=targetLevel(lo)
  -- Timing uses the whole current guide, independently of the suggestion window.
  -- Hidden/unknown branches do not establish forgotten-quest history.
  for i,s in ipairs(steps) do
    local shown=C.Call(RXP.IsStepShown,s,g,"PhaseCheck")
    if s.phase then
      local phase=tonumber(RXP.settings and RXP.settings.profile and RXP.settings.profile.phase) or 5
      local lo,hi=tostring(s.phase):match("(%d+)%-(%d+)")
      lo=tonumber(lo) or tonumber(s.phase); hi=tonumber(hi) or 65535
      if not lo or phase<lo or phase>hi then shown=false end
    end
    local lv=intendedLevel(s,fallback)
    if shown==true then fallback=lv end
    if i==cur then curLevel=lv end
    local inWindow=i>=math.max(1,cur-ns.db.rxpLookbehind) and i<=cur+ns.db.rxpRawScanLimit
    if inWindow and i>=cur and shown==true then forward=forward+1 end
    inWindow=inWindow and forward<=ns.db.rxpLookahead
    -- 顺路: zones of the next N shown steps (step zone, goto/accept/complete element zones).
    local near=i>=cur and shown==true and nearCount<nearN
    if near then
      nearCount=nearCount+1
      local z=zoneOfStep(s); if z then nearZones[z]=true end
      for _,e in ipairs(s.elements or {}) do local ez=zoneOfStep(s,e); if ez then nearZones[ez]=true end end
    end
    for _,e in ipairs(s.elements or {}) do
      local id=tonumber(e.questId)
      if id and id>0 and (e.tag=="accept" or e.tag=="complete" or e.tag=="turnin") then
        present[id]=true
        local location=(type(e.wx)=="number" and type(e.wy)=="number" and e.instance~=nil) and
          {x=e.wx,y=e.wy,instance=e.instance,zone=e.zone or s.zone,npc=e.npcName or e.npcId or e.npc} or nil
        -- accept/turnin elements usually lack wx/wy; a goto in the same step is the NPC spot.
        if not location then
          for _,gx in ipairs(s.elements) do
            if gx.tag=="goto" and type(gx.wx)=="number" and type(gx.wy)=="number" and gx.instance~=nil then
              location={x=gx.wx,y=gx.wy,instance=gx.instance,zone=gx.zone or s.zone,npc=e.npcName or e.npcId or e.npc,fromGoto=true}
              break
            end
          end
        end
        if shown==true then
          local t=timing[id]
          if not t then t={known=trusted,currentStep=cur,guide=title}; timing[id]=t end
          local key=e.tag.."Index"
          if not t[key] and (e.tag=="accept" or not t.acceptIndex or i>=t.acceptIndex) then
            t[key]=i; t[e.tag.."Level"]=lv; t[e.tag.."Location"]=location
            if e.tag=="accept" then
              for _,tag in ipairs({"complete","turnin"}) do
                if t[tag.."Index"] and t[tag.."Index"]<i then
                  t[tag.."Index"],t[tag.."Level"],t[tag.."Location"]=nil,nil,nil
                end
              end
            end
          end
        end
        if inWindow then out[#out+1]={questId=id,tag=e.tag,index=i,stepId=s.stepId,past=trusted and i<cur,
          timingKnown=trusted,plannedLevel=lv,
          skipped=trusted and type(data.stepSkip)=="table" and data.stepSkip[s.index or i]==true,shown=shown,
          location=location} end
      end
    end
  end
  for _,t in pairs(timing) do t.currentLevel=curLevel end
  return out,title,cur,timing,present,nearZones
end
-- 0.6.2 pack scan (read-only). Sources, RXPGuides installed copy:
--   GuideLoader.lua:2-3   addon.guides / addon.guideList (RXP = addon, RXPGuides.lua:2771)
--   GuideLoader.lua:159-200 guides["group||name"]=guide; guideList[display].names_={name,group}
--   GuideLoader.lua:1144  guide.group (raw #group); RXPGuides.lua:1452 RXPCData.currentGuideGroup
--   GuideLoader.lua:998-1004 "#optional" on a step -> step.optional (string "")
--   GuideLoader.lua:1033 element.tag; functions.lua:4078-4091 .abandon -> element.ids
--   GuideLoader.lua:896-918/958 cached guides may carry metadata only (no .steps) until
--   RXP fetches them; those are counted as "unparsed" and never fetched by us.
local guideIndex=setmetatable({},{__mode="k"})
local function norm(s)
  if type(s)~="string" then return "" end
  s=s:gsub("^%*",""):gsub("（","("):gsub("）",")"):gsub("%s+","")
  return s:lower()
end
A.Norm=norm
-- His main pack: "RestedXP Forever Dungeon Guide (H)" / "RestedXP无限服地下城指南（部落）" /
-- "RestedXP 无限 地下城指南 (部落)". The speedrun and 生存 packs are not dungeon packs.
function A.IsDungeonPackName(s)
  local n=norm(s)
  return (n:find("dungeon",1,true) or n:find("地下城",1,true)) and true or false
end
local function levelOf(name)
  local lo=type(name)=="string" and name:gsub("–","-"):match("(%d+)%s*%-%s*%d+")
  return tonumber(lo)
end
-- Static per-guide index (guide tables are immutable once parsed): quest ID -> step
-- indices of accept/complete/turnin, plus .abandon IDs and #optional .abandon IDs.
local function indexGuide(g)
  if type(g)~="table" or type(g.steps)~="table" then return nil end
  -- Keyed by the steps table: RXP may rebuild currentGuide.steps in place (GuideWindow.lua:1618).
  local hit=guideIndex[g.steps]
  if hit then return hit end
  local idx={at={},abandon={},optAbandon={}}
  for i,s in ipairs(g.steps) do
    if type(s)=="table" then
      for _,e in ipairs(type(s.elements)=="table" and s.elements or {}) do
        if type(e)=="table" then
          local id=tonumber(e.questId)
          if id and id>0 and (e.tag=="accept" or e.tag=="complete" or e.tag=="turnin") then
            local list=idx.at[id]; if not list then list={}; idx.at[id]=list end
            list[#list+1]=i
          elseif e.tag=="abandon" then
            for _,aid in ipairs(type(e.ids)=="table" and e.ids or {}) do
              aid=tonumber(aid)
              if aid and aid>0 then
                idx.abandon[aid]=true
                if s.optional~=nil and s.optional~=false then idx.optAbandon[aid]=true end
              end
            end
          end
        end
      end
    end
  end
  guideIndex[g.steps]=idx
  return idx
end
-- Guides of the current pack: same normalized #group, plus every guide listed under
-- the same guideList display group as the current guide.
local function packGuides(cur)
  local guides=type(RXP.guides)=="table" and RXP.guides or {}
  local data=RXPCData or {}
  local group=norm(cur.group or data.currentGuideGroup)
  local out,seen={},{}
  local function take(g) if type(g)=="table" and not seen[g] then seen[g]=true; out[#out+1]=g end end
  take(cur)
  if group~="" then
    for _,g in pairs(guides) do if type(g)=="table" and norm(g.group)==group then take(g) end end
  end
  local display
  for name,list in pairs(type(RXP.guideList)=="table" and RXP.guideList or {}) do
    local names=type(list)=="table" and list.names_
    if type(names)=="table" then
      local mine=false
      for _,n in ipairs(names) do
        if type(n)=="table" and n.name==cur.name and (cur.group==nil or norm(n.group)==norm(cur.group)) then mine=true end
      end
      if mine then
        display=display or name
        for _,n in ipairs(names) do
          if type(n)=="table" and type(n.group)=="string" and type(n.name)=="string" then
            take(guides[n.group.."||"..n.name] or guides["*"..n.group.."||"..n.name])
          end
        end
      end
    end
  end
  return out,display
end
-- Pack facts for abandon advice: laterUse[id] (current guide at/after the current step,
-- or another chapter of the same pack), present[id], abandon/optAbandon[id].
function A:Pack()
  if not self:IsReady() then return nil end
  local cur=RXP.currentGuide
  local data=RXPCData or {}
  local curIndex,trusted=resolveCurrent(cur.steps,data)
  local key=tostring(cur)..":"..tostring(cur.steps)..":"..curIndex..":"..tostring(trusted)..":"..tostring(RXP.guides)..":"..tostring(RXP.guideList)
  if self.packCache and self.packCache.key==key then return self.packCache.pack end
  local guides,display=packGuides(cur)
  local name=(display and display:gsub("^%*","")) or cur.group or data.currentGuideGroup or cur.displayName or cur.name or "RXP"
  local pack={name=name,group=cur.group,guides=#guides,parsed=0,unparsed=0,laterUse={},present={},abandon={},optAbandon={},trusted=trusted}
  pack.isDungeonPack=A.IsDungeonPackName(name) or A.IsDungeonPackName(cur.group) or A.IsDungeonPackName(data.currentGuideGroup)
  local curLo=levelOf(cur.name)
  for _,g in ipairs(guides) do
    local isCurrent=g==cur or (g.name==cur.name and norm(g.group)==norm(cur.group))
    -- RXP's live currentGuide may be a separate table from its guides[] entry:
    -- the live one (indexed against the current step) stands for both.
    local duplicate=isCurrent and g~=cur
    local idx=not duplicate and indexGuide(g)
    if duplicate then
      -- skip
    elseif idx then
      pack.parsed=pack.parsed+1
      for id in pairs(idx.abandon) do pack.abandon[id]=true; pack.present[id]=true end
      for id in pairs(idx.optAbandon) do pack.optAbandon[id]=true end
      for id,list in pairs(idx.at) do
        pack.present[id]=true
        if not pack.laterUse[id] then
          if isCurrent then
            -- Unknown position: count every use of the current guide (leans 保留).
            for _,i in ipairs(list) do
              if not trusted or i>=curIndex then pack.laterUse[id]="当前指南第 "..i.." 步"; break end
            end
          else
            local lo=levelOf(g.name)
            if not lo or not curLo or lo>=curLo then pack.laterUse[id]="后续章节「"..tostring(g.name).."」" end
          end
        end
      end
    else
      pack.unparsed=pack.unparsed+1
    end
  end
  pack.complete=pack.unparsed==0
  self.packCache={key=key,pack=pack}
  return pack
end
