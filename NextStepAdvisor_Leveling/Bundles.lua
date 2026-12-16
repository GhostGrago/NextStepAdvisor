-- Presentation-only travel bundles. Never changes ranking or a guide's order.
local _,ns=...
local B={}; ns.Bundles=B
function B:Location(c)
 local t=c.timing or {}
 if c.stage=="progress" then return t.completeLocation or c.location end
 return c.location
end
local function area(c)
 local p=B:Location(c)
 if not p then return nil end
 return p.zone or c.zone or (p.map and ("地图 "..p.map))
end
local function index(c)
 local t=c.timing or {}
 return (c.stage=="turnin" and t.turninIndex) or (c.stage=="progress" and t.completeIndex) or c.routeIndex or 1e9
end
function B:Build(r)
 local ordered,loose={},{}
 for _,c in ipairs(r.candidates or {}) do
  if c.kind=="quest" and c.eligible and not c.urgentTurnin and not (c.flags or {}).forgotten then
   if c.rxp then
    -- Quiet loop hand-ins outside the lookahead do not become travel nags.
    local i=index(c)
    if i>=(r.rxpStep or 0) and i<=(r.rxpStep or 0)+ns.db.rxpLookahead then ordered[#ordered+1]=c end
   elseif c.stage~="turnin" then loose[#loose+1]=c end
  end
 end
 table.sort(ordered,function(a,b) if index(a)~=index(b) then return index(a)<index(b) end; return a.key<b.key end)
 local groups,current={},nil
 local function add(c,route)
  local zone=area(c); local p=self:Location(c)
  local near=current and p and current.location and p.instance==current.location.instance and
   type(p.x)=="number" and type(p.y)=="number" and type(current.location.x)=="number" and type(current.location.y)=="number" and
   (p.x-current.location.x)^2+(p.y-current.location.y)^2<=1500^2
  if not zone then current=nil; return end
  if not current or current.zone~=zone or not near or current.route~=route then
   current={kind="bundle",zone=zone,members={},doing=0,turnins=0,location=p,route=route}
   groups[#groups+1]=current
  end
  current.members[#current.members+1]=c
  if c.stage=="turnin" then current.turnins=current.turnins+1 else current.doing=current.doing+1 end
 end
 for _,c in ipairs(ordered) do add(c,true) end
 current=nil
 table.sort(loose,function(a,b) return a.key<b.key end)
 for _,c in ipairs(loose) do add(c,false) end
 local out={}
 for _,g in ipairs(groups) do
  if #g.members>1 then
   g.key="bundle:"..g.members[1].key
   g.title=("去 %s：做 %d 个、交 %d 个"):format(g.zone,g.doing,g.turnins)
   out[#out+1]=g
  end
 end
 -- Only bundle the first travel action. Never hide an urgent individual action.
 local top=(r.top or {})[1]; local chosen
 if top and not top.urgentTurnin and not (top.flags or {}).forgotten then
  for _,g in ipairs(out) do
   for _,c in ipairs(g.members) do
    if c.key==top.key and (not g.route or c==g.members[1]) then chosen=g end
   end
  end
 end
 r.bundles,r.bundle=out,chosen
 return out,chosen
end
