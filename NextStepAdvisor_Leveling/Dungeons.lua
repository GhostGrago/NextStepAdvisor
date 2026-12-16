local _,ns=...
local D={buildCount=0}; ns.Dungeons=D
function D:Invalidate() self.list=nil; self.questIndex=nil end
local function fallback()
  local out={}
  for _,d in ipairs(ns.Fallback.dungeons or {}) do
    local keys=ns.DungeonKeys:Resolve(d.k)
    if not keys then ns.DungeonKeys:Unknown("Fallback",d.k) else
      local bosses={}
      for _,b in ipairs(d.bosses or {}) do
        local items,seen={},{}
        for _,it in ipairs(b.i or {}) do
          if not seen[it[1]] then seen[it[1]]=true; items[#items+1]={id=it[1],req=it[2],p=it[4],pUnit="percent"} end
        end
        bosses[#bosses+1]={name=b.n,kind=b.t,items=items,dropCount=b.dropCount or #items,denominatorApprox=not b.dropCount}
      end
      for _,key in ipairs(keys) do
        local qs=ns.Copy(d.quests or {})
        for _,q in ipairs(qs) do q.source="Fallback" end
        out[#out+1]={key=key,name=d.n,lo=d.lo,hi=d.hi,bosses=bosses,quests=qs,source="Fallback"}
      end
    end
  end
  return out
end
function D:Build()
  if self.list then return self.list end
  self.buildCount=self.buildCount+1
  ns.DungeonKeys.unmapped={}
  local by,list={},{}
  -- Increasing priority, independently for each field and each quest ID.
  local readers={{name="Fallback",fn=fallback},{name=ns.AdapterFDR.name,a=ns.AdapterFDR},
    {name=ns.AdapterGI.name,a=ns.AdapterGI},{name=ns.AdapterDF.name,a=ns.AdapterDF}}
  for _,reader in ipairs(readers) do
    local ok,rows=pcall(function() return reader.a and reader.a:Read() or reader.fn() end)
    if not ok then
      if reader.a then reader.a.lastFailure=tostring(rows) end
      rows={}; self.lastFailure=reader.name.." 数据结构不兼容"
    elseif reader.a then reader.a.lastFailure=nil end
    for _,row in ipairs(rows) do
      local e=by[row.key]
      if not e then
        local k=ns.DungeonKeys.entries[row.key]
        e={key=row.key,instanceID=k.instanceID,wing=k.wing,src={},quests={},questMap={},bosses={},conflicts={}}
        by[row.key]=e; list[#list+1]=e
      end
      for _,field in ipairs({"name","lo","hi","entrance","side"}) do
        local v=row[field]
        if v~=nil and not (field=="name" and row.shared and e.name) then
          if (field=="lo" or field=="hi") and e[field] and e[field]~=v then e.conflicts[#e.conflicts+1]=field..":"..tostring(e[field]).." -> "..tostring(v) end
          e[field]=ns.Copy(v); e.src[field]=reader.name
        end
      end
      if row.bosses and #row.bosses>0 then e.bosses=ns.Copy(row.bosses); e.src.loot=reader.name end
      if row.shared then e.shared=true end
      if row.quests and #row.quests>0 then
        e.src.quests=reader.name
        for _,q in ipairs(row.quests) do
          if q.id then
            local old=e.questMap[q.id]
            if not old then old={id=q.id}; e.questMap[q.id]=old; e.quests[#e.quests+1]=old end
            old.src=old.src or {}
            for field,value in pairs(q) do
              if value~=nil then old[field]=ns.Copy(value); old.src[field]=reader.name end
            end
            old.source=reader.name
          end
        end
      end
      if reader.name=="DungeonsForever" then e.provenanceDF=true end
    end
  end
  local index={}
  for _,e in ipairs(list) do
    e.src.range=e.src.lo or e.src.hi
    e.name=e.name or e.key
    -- Multi-wing instances have shared task pools; an instance is not multiple independent runs.
    if e.instanceID==189 or e.instanceID==429 or e.instanceID==329 then e.shared=true end
    for _,q in ipairs(e.quests) do
      local old=index[q.id]
      if not old or (q.source=="DungeonsForever") or (old.source=="Fallback" and q.source~="Fallback") then index[q.id]=q end
    end
    e.questMap=nil
  end
  table.sort(list,function(a,b) if (a.lo or 99)~=(b.lo or 99) then return (a.lo or 99)<(b.lo or 99) end; return a.key<b.key end)
  self.list,self.questIndex=list,index
  return list
end
-- Dungeons whose entrance is inside a faction capital (instanceID -> owning faction).
-- Kai: shown grey, never top 3, never prompted, never use the dungeon slot.
D.HOSTILE_CAPITAL={[34]="Alliance",[389]="Horde"}
function D:Hostile(d)
  local owner=type(d)=="table" and self.HOSTILE_CAPITAL[d.instanceID]
  local faction=ns.Compat.Call(UnitFactionGroup,"player")
  return owner~=nil and owner~=false and type(faction)=="string" and owner~=faction or false
end
function D:InWindow(d)
  local lv=ns.Compat.Level()
  return d.lo and d.hi and d.hi>=lv-ns.db.dungeonBelow and d.lo<=lv+ns.db.dungeonAbove
end
function D:Evaluate(e,eq)
  local best,pending,unknownP={},0,0
  local function upgrade(id,p,source,required,approx)
    local delta,pct,slot,label=ns.Gear:Upgrade(id,eq,required)
    if delta==nil then if pct=="pending" then pending=pending+1 end; return nil end
    if delta<=0 then return nil end
    return {id=id,delta=delta,pct=pct,slot=slot,label=label,p=p,contribution=delta*p,from=source,approx=approx}
  end
  local function put(u)
    if u and (not best[u.slot] or best[u.slot].contribution<u.contribution) then best[u.slot]=u end
  end
  for _,b in ipairs(e.bosses or {}) do
    local denom=math.max(1,b.dropCount or #b.items)
    for _,it in ipairs(b.items) do
      local p=tonumber(it.p)
      local approx=p==nil or b.denominatorApprox
      if p==nil then p=1/denom; unknownP=unknownP+1 else p=math.max(0,math.min(1,p/100)) end
      put(upgrade(it.id,p,b.name,it.req,approx))
    end
  end
  local xp,eff,known,unknown,open,inlog,questIDs,details=0,0,0,0,0,0,{},{}
  for _,q in ipairs(e.quests) do
    local active=ns.Quests:InLog(q.id)
    local allowed,flags=ns.Quests:Eligibility(q.id,q,active)
    local c=ns.Quests:Candidate(q.id,q)
    -- Turnins are already directly recommended; do not count them again as a dungeon run.
    if allowed==true and not (active and active.complete) then
      open=open+1; questIDs[q.id]=true; if active then inlog=inlog+1 end
      local value=c.xp
      if value then
        known=known+1; xp=xp+value
        eff=eff+value*(active and ns.db.xpInProgressMul or ns.db.xpNotAcceptedMul)
      else unknown=unknown+1 end
      for _,id in ipairs(q.r or {}) do put(upgrade(id,1,"固定任务奖励")) end
      local choice
      for _,id in ipairs(q.c or {}) do
        local u=upgrade(id,1,"多选一任务奖励")
        if u and (not choice or u.delta>choice.delta) then choice=u end
      end
      put(choice)
    end
    details[#details+1]={id=q.id,title=c.title,flags=flags,eligible=allowed,xp=c.xp}
  end
  local upgrades,sum={},0
  for _,u in pairs(best) do upgrades[#upgrades+1]=u; sum=sum+u.contribution end
  table.sort(upgrades,function(a,b) if a.contribution~=b.contribution then return a.contribution>b.contribution end; return a.id<b.id end)
  -- No GearInsight: no gear estimate at all (nil, not 0).
  if not ns.Gear:Available() then sum=nil; upgrades={}; pending=0 end
  local loc=e.entrance and ns.Geo:FromMap(e.entrance.map,e.entrance.x,e.entrance.y)
  local distance,status=ns.Geo:Distance(loc)
  local hostile=self:Hostile(e)
  return {key="d:"..e.key,kind="dungeon",d=e,title=e.name,groupRequired=true,eligible=not hostile,hostile=hostile or nil,stage="dungeon",
    xp=known>0 and xp or nil,rawXP=known>0 and xp or nil,effectiveBeforePenalty=known>0 and eff or nil,
    unknownXP=unknown,knownXP=known,questIDs=questIDs,questDetails=details,upgrades=upgrades,sumDelta=sum,
    pending=pending,unknownP=unknownP,questsOpen=open,questsInLog=inlog,location=loc,distance=distance,distanceStatus=status,
    flags={hostileCapital=hostile or nil},provenanceDF=e.provenanceDF}
end
