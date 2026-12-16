local _,ns=...
local C=ns.Compat
local A={name="Questie",testedVersion="12.9.0",xpCache={}}; ns.AdapterQuestie=A
function A:IsReady() return type(Questie)=="table" and type(Questie.API)=="table" and Questie.API.isReady==true end
C.Adapter(A,"Questie",{"API.isReady","API.RegisterOnReady"})
local baseProbe=A.Probe
function A:Probe()
  local p=baseProbe(self)
  if self:IsReady() then
    for _,entry in ipairs({{"QuestieDB","QueryQuestSingle"},{"QuestXP","GetQuestLogRewardXP"},{"ZoneDB","GetUiMapIdByAreaId"}}) do
      if not self:Module(entry[1],entry[2]) then p.missing[#p.missing+1]=entry[1].."."..entry[2] end
    end
  end
  p.ok=p.ready and #p.missing==0
  return p
end
function A:Invalidate() self.xpCache={}; self.locCache={}; self.probe=nil end
function A:WatchReady()
  local api=type(Questie)=="table" and Questie.API
  if type(api)~="table" or type(api.RegisterOnReady)~="function" or self.registered==tostring(api) then return end
  self.registered=tostring(api)
  pcall(api.RegisterOnReady,function() A:Invalidate(); if ns.MarkDirty then ns.MarkDirty("all") end end)
end
function A:Module(name,method)
  if not self:IsReady() or type(QuestieLoader)~="table" then return nil end
  local m=C.Call(QuestieLoader.ImportModule,QuestieLoader,name)
  if type(m)=="table" and type(m[method])=="function" then return m end
end
function A:Field(id,field)
  local m=self:Module("QuestieDB","QueryQuestSingle")
  if m then return C.Call(m.QueryQuestSingle,id,field) end
end
function A:GetQuest(id)
  if not self:IsReady() then return nil end
  local name=self:Field(id,"name"); if not name then return nil end
  local q={id=id,name=name}
  for _,f in ipairs({"questLevel","requiredLevel","requiredClasses","requiredRaces","preQuestSingle","preQuestGroup","exclusiveTo","startedBy","finishedBy"}) do q[f]=ns.Copy(self:Field(id,f)) end
  return q
end
-- 0.6.2: who starts a quest (QuestieDB startedBy = {creatures, objects, items}).
-- Returns name (or nil) and kind "npc"/"object"/"item" (nil when unknown).
function A:StartNPC(id)
  if not self:IsReady() then return nil,nil end
  local e=self:Field(id,"startedBy")
  if type(e)~="table" then return nil,nil end
  local function first(t) return type(t)=="table" and t[1] or nil end
  local npc,obj,item=first(e[1]),first(e[2]),first(e[3])
  if npc then
    local db=self:Module("QuestieDB","QueryNPCSingle")
    local name=db and C.Call(db.QueryNPCSingle,npc,"name")
    return type(name)=="string" and name or nil,"npc"
  elseif obj then
    local db=self:Module("QuestieDB","QueryObjectSingle")
    local name=db and C.Call(db.QueryObjectSingle,obj,"name")
    return type(name)=="string" and name or nil,"object"
  elseif item then
    return nil,"item"
  end
  return nil,nil
end
function A:IsDoable(id)
  local m=self:Module("QuestieDB","IsDoable")
  if m then return C.Call(m.IsDoable,id) end
end
function A:GetXP(id)
  -- 0.6.1: allowed in combat (pure Lua lookup, cached per id+level) so an in-combat
  -- rebuild keeps quest XP instead of ranking everything as unknown.
  if not self:IsReady() then return nil end
  local key=id..":"..C.Level()..":"..tostring(ns.db and ns.db.questieXPScale or 2); local v=self.xpCache[key]
  if v~=nil then return v~=false and v or nil end
  local m=self:Module("QuestXP","GetQuestLogRewardXP")
  local xp=m and C.Call(m.GetQuestLogRewardXP,m,id)
  xp=tonumber(xp); if not xp or xp<=0 then xp=nil end
  -- 0.6.15: Questie computes Classic values; Forever pays about twice that (checked in game:
  -- 探水棒 Questie 6300, quest log 12600). Scale is a setting.
  if xp then xp=math.floor(xp*(tonumber(ns.db and ns.db.questieXPScale) or 2)+.5) end
  self.xpCache[key]=xp or false; return xp
end
function A:LastJourneyEvent()
  local j=type(Questie)=="table" and Questie.db and Questie.db.char and Questie.db.char.journey
  if type(j)~="table" then return {} end
  local out,times={},{}
  for i,e in ipairs(j) do
    if type(e)=="table" and e.Event=="Quest" and tonumber(e.Quest) then
      local stamp=tonumber(e.Timestamp) or i
      if not times[e.Quest] or stamp>=times[e.Quest] then times[e.Quest]=stamp; out[e.Quest]=e.SubType end
    end
  end
  return out
end
-- Static spawn lists are cached per quest/action until Invalidate (Questie ready,
-- level-up, /nsa refresh). Only the nearest point is recomputed on movement.
A.locCache={}
function A:InvalidateXP() self.xpCache={} end
function A:Spawns(id,action)
  local key=tostring(id)..":"..action
  local hit=self.locCache[key]
  if hit then return hit end
  local e=self:Field(id,action=="accept" and "startedBy" or "finishedBy")
  local npcs=type(e)=="table" and e[1]
  local db=self:Module("QuestieDB","QueryNPCSingle")
  local zone=self:Module("ZoneDB","GetUiMapIdByAreaId")
  if not (type(npcs)=="table" and db and zone) then return nil end
  local list={}
  for _,npc in ipairs(npcs) do
    local spawns=C.Call(db.QueryNPCSingle,npc,"spawns")
    local name
    for area,coords in pairs(type(spawns)=="table" and spawns or {}) do
      local map=C.Call(zone.GetUiMapIdByAreaId,zone,area)
      local info=C.Call(C_Map and C_Map.GetMapInfo,map)
      local zoneName=type(info)=="table" and info.name or ("区域 "..tostring(area))
      name=name or C.Call(db.QueryNPCSingle,npc,"name") or ("NPC "..tostring(npc))
      for _,xy in ipairs(type(coords)=="table" and coords or {}) do
        if type(xy)=="table" and tonumber(xy[1]) and tonumber(xy[2]) then
          local loc=ns.Geo:FromMap(map,xy[1]/100,xy[2]/100) or {}
          loc.map=map; loc.zone=zoneName; loc.npc=name
          list[#list+1]=loc
        end
      end
    end
  end
  -- Negative results are not cached: Questie may still be loading its database.
  if #list>0 then self.locCache[key]=list end
  return list
end
function A:Location(id,action)
  if action~="accept" and action~="turnin" then return nil end
  local list=self:Spawns(id,action)
  if not list then return nil end
  local best,dist
  for _,loc in ipairs(list) do
    local d=ns.Geo:Distance(loc)
    if not best or (d and (not dist or d<dist)) then best,dist=loc,d end
  end
  return best and ns.Copy(best) or nil
end
