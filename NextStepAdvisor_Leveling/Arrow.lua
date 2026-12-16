-- Own Blizzard-texture arrow; no handoff that mutates another addon.
local _,ns=...
local A={}; ns.Arrow=A
local C=ns.Compat
local function valid(p)
 return type(p)=="table" and type(p.x)=="number" and type(p.y)=="number" and p.instance~=nil and p.x==p.x and p.y==p.y and math.abs(p.x)<math.huge and math.abs(p.y)<math.huge
end
A.Valid=valid
-- HereBeDragons world axes: +X = west, +Y = north (HereBeDragons-2.0.lua:446,
-- x,y = left - width*x, top - height*y). Facing is radians counterclockwise from
-- north, and texture rotation is counterclockwise, so the screen angle is
-- atan2(dx,dy) - facing (equivalent to HBD:GetWorldVector's atan2(-dx,dy) convention
-- after its own sign flip). North target with north facing => 0 (up); west => +pi/2 (left).
function A.Heading(dx,dy,facing)
 return math.atan2(dx,dy)-(facing or 0)
end
function A:Init()
 if self.frame then return end
 local f=CreateFrame("Frame","NextStepAdvisorArrow",UIParent)
 self.frame=f; f:SetSize(150,76); f:SetPoint("TOP",UIParent,"TOP",0,-115); f:SetClampedToScreen(true)
 local tex=f:CreateTexture(nil,"ARTWORK"); self.texture=tex
 tex:SetTexture("Interface\\Minimap\\MinimapArrow"); tex:SetSize(38,38); tex:SetPoint("TOP")
 self.label=f:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 self.label:SetPoint("TOP",tex,"BOTTOM",0,-3); self.label:SetWidth(150); self.label:SetWordWrap(false)
 local dt=0
 f:SetScript("OnUpdate",function(_,elapsed)
  dt=dt+elapsed; if dt<0.15 then return end; dt=0
  A:Update() -- 0.6.1: heading/distance keep updating in combat (own frame only)
 end)
 f:Hide()
end
function A:Select(c)
 self.route=nil; self.routeHop=nil
 self.selected=c and c.key or nil
 self:Target(c)
end
function A:Target(c)
 local p=c and ns.Bundles:Location(c)
 self.target=valid(p) and ns.Copy(p) or nil; self.title=c and c.title
 self.currentKey=self.target and c and c.key or nil
 self:Update()
end
-- Route hops: the arrow walks the route and auto-advances on arrival (Kai: on by default).
function A:SetRoute(steps,index)
 self.route={steps=steps or {},index=index or 1}
 self:ApplyRoute()
end
function A:ApplyRoute()
 local r=self.route
 if not r then return false end
 -- Text-only hops are skipped: the arrow points to the next hop that has coordinates.
 for i=math.max(1,r.index),#r.steps do
  local s=r.steps[i]
  if type(s)=="table" and valid(s.location) then
   r.index=i
   self.routeHop={key="route:hop",title=s.title,location=s.location,routeIndex=i}
   self:Target(self.routeHop)
   return true
  end
 end
 self:ClearRoute()
 return false
end
function A:ClearRoute()
 self.route=nil; self.routeHop=nil
 self:Sync(ns.Advisor.result or {})
end
-- Called by every successful Flush, in combat too.
function A:Sync(r)
 r=r or {}
 if self.routeHop then self:Target(self.routeHop);return end
 local selected
 if self.selected then
  for _,c in ipairs(r.candidates or {}) do if c.key==self.selected then selected=c; break end end
  if not selected then self.selected=nil end
 end
 self:Target(selected or (r.top or {})[1])
end
function A:Update()
 if not self.frame then return end
 if not ns.db.arrow then self.frame:Hide(); return end
 local p=ns.Geo:Player(); local t=self.target; local facing=C.Call(GetPlayerFacing)
 if not valid(t) or not valid(p) or p.instance~=t.instance or type(facing)~="number" or facing~=facing or math.abs(facing)==math.huge then self.frame:Hide(); return end
 local dx,dy=t.x-p.x,t.y-p.y
 local distance=math.sqrt(dx*dx+dy*dy)
 if self.route and self.routeHop and ns.db.arrowAutoNext and distance<=(tonumber(ns.db.arrowArriveYards) or 30) then
  -- Arrived at this hop: advance (or clear after the last one).
  self.route.index=(self.routeHop.routeIndex or self.route.index)+1
  self:ApplyRoute()
  return
 end
 local angle=A.Heading(dx,dy,facing)
 self.heading,self.distance=angle,distance
 if self.texture.SetRotation then self.texture:SetRotation(angle)
 else
  local s,c=math.sin(angle)*0.5,math.cos(angle)*0.5
  self.texture:SetTexCoord(0.5-c+s,0.5-s-c,0.5-c-s,0.5-s+c,0.5+c+s,0.5+s-c,0.5+c-s,0.5+s+c)
 end
 self.label:SetText((self.title or "目标")..(" · %.0f码"):format(distance)); self.frame:Show()
end
function A:Toggle()
 ns.db.arrow=not ns.db.arrow
 if not ns.db.arrow then if self.frame then self.frame:Hide() end
 else self:Sync(ns.Advisor.result or {}); ns.MarkDirty("geo") end
end
