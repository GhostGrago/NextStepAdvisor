-- Runtime-only interop. No source records, strings, coordinates or datasets embedded.
-- Verified access paths: Core/Core.lua:16; Core/Data/Data_Dungeons.lua:3;
-- Data_DungeonLoot.lua:2; Data_DungeonQuests.lua:3; Data_DungeonEntry.lua:3.
local _,ns=...
local C=ns.Compat
local A={name="DungeonsForever",testedVersion="2.1.95"}; ns.AdapterDF=A
function A:IsReady()
  local g=_G.DF_NS
  return C.Loaded(self.name) and type(g)=="table" and type(g.DungeonData)=="table" and type(g.DungeonData.dungeons)=="table"
end
C.Adapter(A,"DF_NS",{"DungeonData.dungeons","DungeonLoot","DungeonQuests","DungeonEntry"})
function A:QuestStart(id,q)
  if not self:IsReady() then return nil end
  local g=_G.DF_NS
  local starts=type(g.DungeonQuestStartLoc)=="table" and g.DungeonQuestStartLoc[id]
  local npc=type(g.DungeonQuestStartNpc)=="table" and g.DungeonQuestStartNpc[id]
  local row=type(starts)=="table" and starts or (type(npc)=="table" and npc)
  local map=row and tonumber(row[3]); local x=row and tonumber(row[4]); local y=row and tonumber(row[5])
  local p=map and x and y and ns.Geo:FromMap(map,x/100,y/100) or {}
  p.map=map; p.npc=(type(npc)=="table" and npc[2]) or (q and q[5])
  p.zone=(q and q[6]) or (type(starts)=="table" and starts[6])
  if p.npc or p.zone or p.map then return p end
end
function A:Read()
  if not self:IsReady() then return {} end
  local g=_G.DF_NS; local out={}
  for _,d in ipairs(g.DungeonData.dungeons) do
    local keys=ns.DungeonKeys:Resolve(d.id)
    if not keys then ns.DungeonKeys:Unknown(self.name,d.id) else
      local bosses={}
      for _,b in ipairs((g.DungeonLoot or {})[d.id] or {}) do
        local items,seen={},{}
        for _,it in ipairs(type(b[5])=="table" and b[5] or {}) do
          local id=tonumber(it[1])
          if id and not seen[id] then
            seen[id]=true; items[#items+1]={id=id,p=tonumber(it[2]),pUnit="percent"}
          end
        end
        bosses[#bosses+1]={name=b[2] or b[1],kind="source",items=items,dropCount=#items}
      end
      local quests={}
      for _,q in ipairs((g.DungeonQuests or {})[d.id] or {}) do
        if type(q)=="table" and tonumber(q[1]) then
          local gains=type(q[18])=="table" and q[18] or {}
          -- The source exposes one reward list, not an explicit guaranteed/choice contract.
          -- Treat it as choose-one, conservatively; retain no source text or NPC IDs in exports.
          quests[#quests+1]={id=q[1],side=q[2],ml=tonumber(q[3]),ql=tonumber(q[4]),xp=tonumber(gains.xp),
            preQuestGroup=ns.Copy(q[9]),c=ns.Copy(q[10]),className=q[15],r={},start=self:QuestStart(q[1],q),source=self.name}
        end
      end
      local e=(g.DungeonEntry or {})[d.id]
      for _,key in ipairs(keys) do
        out[#out+1]={key=key,name=d.name,lo=tonumber(d.levelMin),hi=tonumber(d.levelMax),bosses=bosses,quests=quests,
          -- DungeonEntry[id] = {uiMap, x, y, zoneName} (Data_DungeonEntry.lua:4-7); zone kept in RAM only.
          entrance=type(e)=="table" and tonumber(e[2]) and tonumber(e[3]) and (e[2]~=0 or e[3]~=0)
            and {map=e[1],x=e[2]/100,y=e[3]/100,zone=type(e[4])=="string" and e[4] or nil} or nil,source=self.name}
      end
    end
  end
  return out
end
