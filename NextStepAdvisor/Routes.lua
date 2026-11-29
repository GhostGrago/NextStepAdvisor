-- Independent weighted planner (Dijkstra). Optional runtime flight graph is read-only;
-- converted XR coordinates live only in the returned route table (RAM), never ns.db.
local _,ns=...
local R={};ns.Routes=R
local D=ns.RouteData
function R:Zone(value) return type(value)=='string' and D.aliases[value] or nil end
local function allowed(side,faction)
 return side==nil or side=='' or side=='Neutral' or side=='Both' or side==faction or
  (faction=='Horde' and side=='H') or (faction=='Alliance' and side=='A')
end
-- Transport kind per edge mode. Kai's weights: walk 2 / flight 1 / boat+zeppelin 3.
local KIND={['跑向']='walk',['飞行']='fly',['船']='boat',['飞艇']='zeppelin',['地铁']='tram'}
R.LABEL={walk='跑',fly='飞',boat='船',zeppelin='艇',tram='铁',['local']='近'}
function R:Weight(kind)
 local db=ns.db or {}
 if kind=='fly' then return tonumber(db.routeFlyWeight) or 1 end
 if kind=='boat' or kind=='zeppelin' or kind=='tram' then return tonumber(db.routeBoatWeight) or 3 end
 return tonumber(db.routeWalkWeight) or 2
end
-- XR flyNode fields (XR_DungeonGuide\Data_FlyPath.lua:13-14): n=name, z=zone, m=uiMap,
-- x/y=server world coordinates, f=1 Alliance/2 Horde/3 both, c=0 Eastern Kingdoms/1 Kalimdor.
-- Server x=north, y=west; HBD x=west, y=north. Mapping is UNVERIFIED in game.
function R:XRPosition(n)
 if type(n)~='table' or type(n.x)~='number' or type(n.y)~='number' or type(n.c)~='number' then return nil end
 if n.x~=n.x or n.y~=n.y then return nil end
 return {x=n.y,y=n.x,instance=n.c}
end
local function xrFaction(f,faction)
 if f==nil or f==3 then return true end
 return (f==1 and faction=='Alliance') or (f==2 and faction=='Horde')
end
function R:Find(from,to,faction,walking)
 local start,goal=self:Zone(from),self:Zone(to)
 if not start or not goal then return {known=false,steps={},message='路线未知：当前区域或目的地区域未收录',from=from,to=to} end
 local adj={}
 local order=0
 local function add(a,b,mode,direction,location,departure)
  order=order+1
  local kind=KIND[mode] or 'walk'
  adj[a]=adj[a] or {};adj[a][#adj[a]+1]={to=b,mode=mode,kind=kind,weight=self:Weight(kind),direction=direction,location=location,departure=departure,order=order}
 end
 for _,e in ipairs(D.edges) do
  if allowed(e.faction,faction) and (not walking or e.mode=='跑向' or e.mode=='地铁') then add(e.a,e.b,e.mode,e.direction) end
 end
 local xr=rawget(_G,'XR_DGDB')
 if not walking and type(xr)=='table' and type(xr.flyNode)=='table' then
  local nodes=xr.flyNode
  local graph=(faction=='Horde' and xr.flyAdjH) or (faction=='Alliance' and xr.flyAdjA) or nil
  local function zoneOf(n)
   if type(n)~='table' or not xrFaction(n.f,faction) then return nil end
   return R:Zone(n.z)
  end
  if type(graph)=='table' then
   local ids={}
   for id in pairs(graph) do if type(id)=='number' then ids[#ids+1]=id end end
   table.sort(ids)
   for _,id in ipairs(ids) do
    local links=graph[id];local n=nodes[id];local a=zoneOf(n)
    if a and type(links)=='table' then
     local dests={}
     for dest in pairs(links) do if type(dest)=='number' then dests[#dests+1]=dest end end
     table.sort(dests)
     for _,dest in ipairs(dests) do
      local m=nodes[dest];local b=zoneOf(m)
      -- XR seconds are ignored: only "a link exists" is used; cost is our flight weight.
      if b and b~=a and type(links[dest])=='number' and links[dest]>=0 then
       add(a,b,'飞行',nil,self:XRPosition(m),
        {title='前往飞行点 '..tostring(n.n or n.z),location=self:XRPosition(n),mode='跑向',kind='walk',node=n.n,
         to=m.n})
      end
     end
    end
   end
  end
 end
 -- Dijkstra with a stable tie-break (cost, then hops, then zone id).
 local dist,hops,prev,done={[start]=0},{[start]=0},{},{}
 while true do
  local best
  for node,d in pairs(dist) do
   if not done[node] and (not best or d<dist[best] or (d==dist[best] and (hops[node]<hops[best] or (hops[node]==hops[best] and node<best)))) then best=node end
  end
  if not best or best==goal then break end
  done[best]=true
  for _,e in ipairs(adj[best] or {}) do
   local nd,nh=dist[best]+e.weight,hops[best]+1
   if not done[e.to] and (dist[e.to]==nil or nd<dist[e.to] or (nd==dist[e.to] and nh<hops[e.to])) then
    dist[e.to],hops[e.to],prev[e.to]=nd,nh,{from=best,edge=e}
   end
  end
 end
 if dist[goal]==nil then return {known=false,steps={},message='路线未知：没有已知连接（可尝试其他交通方式）',from=from,to=to} end
 local steps,at={},goal
 while at~=start do
  local p=prev[at];local node=D.nodes[at];local e=p.edge
  local title
  if e.kind=='fly' then title='飞行 → '..node.name..(e.departure and e.departure.to and ('（'..tostring(e.departure.to)..'）') or '')..'（需已开通两端飞行点）'
  else title=e.mode..' '..node.name..(e.direction and ' · '..e.direction or '') end
  table.insert(steps,1,{title=title,location=e.location,mode=e.mode,kind=e.kind,label=R.LABEL[e.kind]})
  if e.departure then
   local dep=e.departure
   table.insert(steps,1,{title=dep.title..'（需已开通）',location=dep.location,mode=dep.mode,kind=dep.kind,label=R.LABEL[dep.kind]})
  end
  at=p.from
 end
 if #steps==0 then steps[1]={title='已在目的地区域；请确认目标坐标',mode='区域内',kind='local',label=R.LABEL['local']} end
 return {known=true,steps=steps,cost=dist[goal],message='区域路线（非精确道路导航）；无耗时估算；无坐标步骤仅供文字参考',from=from,to=to}
end
-- Known neighbours of a zone (or a few known zones) for "unknown zone" hints.
function R:Suggest(value,limit)
 limit=limit or 6
 local id=self:Zone(value);local out,seen={},{}
 if id then
  for _,e in ipairs(D.edges) do
   local n=D.nodes[e.b]
   if e.a==id and n and not n.hub and not seen[n.name] then seen[n.name]=true;out[#out+1]=n.name end
  end
 end
 for _,zid in ipairs(D.order) do
  if #out>=limit then break end
  local n=D.nodes[zid]
  if not seen[n.name] then seen[n.name]=true;out[#out+1]=n.name end
 end
 while #out>limit do table.remove(out) end
 return out
end
local function validEntrance(e)
 return type(e)=='table' and type(e.map)=='number' and type(e.x)=='number' and type(e.y)=='number' and
  e.x==e.x and e.y==e.y and e.x>=0 and e.x<=1 and e.y>=0 and e.y<=1
end
local function mapName(map)
 local C=ns.Compat
 local name=GetMapNameByID and C.Call(GetMapNameByID,map)
 if type(name)~='string' and C_Map and C_Map.GetMapInfo then
  local info=C.Call(C_Map.GetMapInfo,map);name=type(info)=='table' and info.name or nil
 end
 return type(name)=='string' and name or nil
end
-- Real graph zone for a dungeon. Prefers the entrance's own zone; fallback
-- continent/region labels ("东部王国", "黑石山", "达拉然城") are never aliases.
function R:DungeonZone(candidate)
 local d=candidate and candidate.d
 if type(d)~='table' then return nil end
 local options={}
 local entrance=validEntrance(d.entrance) and d.entrance or nil
 if entrance then
  options[#options+1]=entrance.zone
  options[#options+1]=mapName(entrance.map)
 end
 options[#options+1]=candidate.zone;options[#options+1]=d.zone
 for _,fd in ipairs(ns.Fallback and ns.Fallback.dungeons or {}) do
  for _,key in ipairs(ns.DungeonKeys:Resolve(fd.k) or {}) do if key==d.key then options[#options+1]=fd.zone end end
 end
 for _,z in ipairs(options) do if self:Zone(z) then return z,entrance end end
 return nil,entrance
end
function R:Refresh(candidate,destination,walking)
 if ns.Compat.Combat() then return self.cached end
 local p=candidate and ns.Bundles:Location(candidate)
 local zone,entrance
 if candidate and candidate.kind=='dungeon' then
  zone,entrance=self:DungeonZone(candidate)
  if entrance then p=ns.Geo:FromMap(entrance.map,entrance.x,entrance.y) or p end
 else
  zone=candidate and (candidate.zone or (p and p.zone))
 end
 local from=ns.Compat.Call(GetRealZoneText) or ns.Compat.Call(GetZoneText)
 local faction=ns.Compat.Call(UnitFactionGroup,'player')
 local route=self:Find(from,destination or zone,faction,walking)
 if route.known and p and (not destination or self:Zone(destination)==self:Zone(zone)) then
  route.steps[#route.steps+1]={title=(entrance and '前往副本入口' or '前往目标 NPC / 任务位置')..(entrance and (' · %.1f, %.1f'):format(entrance.x*100,entrance.y*100) or ''),
   location=ns.Copy(p),mode='跑向',kind='walk',label=R.LABEL.walk}
 end
 if not route.known then
  local unknown=not self:Zone(from) and from or (not self:Zone(destination or zone) and (destination or zone)) or nil
  route.suggest=self:Suggest(self:Zone(from) and from or nil)
  route.unknownZone=unknown
 end
 if candidate and candidate.kind=='dungeon' and not entrance and not destination then
  route.message=route.message..'；副本入口坐标未知'
 end
 self.cached=route;return route
end
-- Selecting a step hands the remaining route to the arrow, which auto-advances.
function R:Select(step,route,index)
 if ns.Compat.Combat() then return end
 local steps=route and route.steps or {step}
 local i=index or 1
 if not route then i=1 end
 ns.Arrow:SetRoute(steps,i)
end
