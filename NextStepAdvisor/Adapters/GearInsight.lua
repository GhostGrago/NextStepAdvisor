local _,ns=...
local C=ns.Compat
local A={name="GearInsight_Forever",testedVersion="1.1.6"}; ns.AdapterGI=A
local function g() return type(GearInsightForever)=="table" and GearInsightForever end
local function field(t,k) return type(t)=="table" and rawget(t,k) end
function A:IsReady() return g()~=nil end
C.Adapter(A,"GearInsightForever",{"SpecGear.Score","DQ.dungeons","Data.loot.dungeons"})
local baseProbe=A.Probe
function A:Probe()
  local p=baseProbe(self); local root=g(); local data=field(root,"Data")
  local full=field(field(data,"loot"),"dungeons")~=nil
  local exists=C.Call((C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo,"GearInsight_Forever_Plan")
  p.mode=full and (C.Loaded("GearInsight_Forever_Plan") and "split-loaded" or "merged") or (exists and "split-unloaded" or "data-unavailable")
  return p
end
function A:IsMissing(id)
  local fn=field(g(),"ItemMissing")
  return C.Call(fn,id)==true
end
-- Runtime read only (diagnostics); NSA no longer scores with these weights itself.
function A:GetHunterWeights()
  local root=g(); local d=field(root,"SpecGearData")
  local specs=field(d,"specs"); local h=field(specs,"Hunter")
  local w=type(h)=="table" and h[1] and h[1].w
  return type(w)=="table" and ns.Copy(w) or nil
end
-- The only gear-estimate path: GearInsightForever.SpecGear.Score must be a function.
function A:CanScore()
  return type(field(field(g(),"SpecGear"),"Score"))=="function"
end
function A:Score(id,slot)
  local sg=field(g(),"SpecGear")
  local score=C.Call(field(sg,"Score"),id,slot,"Hunter","all",C.Level())
  if type(score)=="number" then return score end
end
function A:MaybeLoad()
  if not ns.db.loadGIPlan or C.Combat() or not ns.UI:IsShown() or self.loadTried then return end
  self.loadTried=true
  local fn=(C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
  local exists=C.Call((C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo,"GearInsight_Forever_Plan")
  if exists then C.Call(fn,"GearInsight_Forever_Plan") end
end
function A:QuestStart(id)
  local dq=field(g(),"DQ"); local quests=field(dq,"quests"); local q=field(quests,id)
  local st=field(q,"st")
  if type(st)~="table" then return nil end
  local map,x,y=tonumber(st.ui),tonumber(st.x),tonumber(st.y)
  local p=map and x and y and ns.Geo:FromMap(map,x/100,y/100) or {}
  p.map=map; p.npc=(st.c and st.c~="" and st.c) or st.n; p.zone=(st.zc and st.zc~="" and st.zc) or st.ze
  return p
end
function A:Read()
  local root=g(); if not root then return {} end
  local out={}; local data=field(root,"Data"); local loot=field(field(data,"loot"),"dungeons")
  for _,d in ipairs(type(loot)=="table" and loot or {}) do
    local keys=ns.DungeonKeys:Resolve(d.nEn)
    if not keys then ns.DungeonKeys:Unknown(self.name,d.nEn) else
      local bosses={}
      for _,b in ipairs(d.bosses or {}) do
        local items,seen={},{}
        for _,it in ipairs(b.items or {}) do
          if tonumber(it.id) and not seen[it.id] then
            seen[it.id]=true; items[#items+1]={id=it.id,req=it.req,p=it.p,pUnit="percent"}
          end
        end
        bosses[#bosses+1]={name=b.n,kind=b.t or "source",items=items,dropCount=#items}
      end
      for _,key in ipairs(keys) do out[#out+1]={key=key,name=d.n,bosses=bosses,source=self.name} end
    end
  end
  local dq=field(root,"DQ")
  for _,d in ipairs(type(dq)=="table" and dq.dungeons or {}) do
    local keys,shared=ns.DungeonKeys:Resolve(d.k)
    if not keys then keys,shared=ns.DungeonKeys:Resolve(d.n) end
    if not keys then ns.DungeonKeys:Unknown(self.name,d.k or d.n) else
      local quests={}
      for _,id in ipairs(d.q or {}) do
        local q=type(dq.quests)=="table" and dq.quests[id]
        quests[#quests+1]={id=id,n=q and q.c,ml=q and q.req,ql=q and q.lv,side=q and q.side,
          xp=q and q.xp,r=ns.Copy(q and q.r or {}),c=ns.Copy(q and q.ch or {}),
          preQuestSingle=ns.Copy(q and q.preAny),preQuestGroup=ns.Copy(q and q.pre),
          classes=ns.Copy(q and q.cls),source=self.name}
      end
      for _,key in ipairs(keys) do
        local e=d.ent
        out[#out+1]={key=key,lo=d.min,hi=d.max,quests=quests,side=d.side,shared=shared,
          entrance=type(e)=="table" and not e.nx and e.ui and e.x and e.y and (e.x~=0 or e.y~=0)
            and {map=e.ui,x=e.x/100,y=e.y/100} or nil,source=self.name}
      end
    end
  end
  return out
end
