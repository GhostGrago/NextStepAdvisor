local _,ns=...
local C=ns.Compat
local G={}; ns.Geo=G
local function hbd()
  if type(LibStub)=="table" and type(LibStub.GetLibrary)=="function" then return C.Call(LibStub.GetLibrary,LibStub,"HereBeDragons-2.0",true) end
  if type(LibStub)=="function" then return C.Call(LibStub,"HereBeDragons-2.0",true) end
end
function G:FromMap(map,x,y)
  if not map or type(x)~="number" or type(y)~="number" or x<0 or x>1 or y<0 or y>1 then return nil end
  local h=hbd()
  if h then
    local wx,wy,inst=C.Call(h.GetWorldCoordinatesFromZone,h,x,y,map)
    if wx and wy and inst~=nil then return {x=wx,y=wy,instance=inst} end
  end
  if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
    local inst,vec=C.Call(C_Map.GetWorldPosFromMapPos,map,CreateVector2D(x,y))
    if vec and vec.GetXY then
      local wy,wx=C.Call(vec.GetXY,vec) -- Blizzard vector axes -> HBD axes.
      if wx and wy and inst~=nil then return {x=wx,y=wy,instance=inst} end
    end
  end
end
function G:Player()
  local h=hbd()
  if h then
    local x,y,inst=C.Call(h.GetPlayerWorldPosition,h)
    if x and y and inst~=nil then return {x=x,y=y,instance=inst} end
  end
  local map=C.Call(C_Map and C_Map.GetBestMapForUnit,"player")
  local pos=map and C.Call(C_Map and C_Map.GetPlayerMapPosition,map,"player")
  if pos and pos.GetXY then local x,y=C.Call(pos.GetXY,pos); return self:FromMap(map,x,y) end
end
function G:Distance(target)
  local p=self.player or self:Player()
  if not p or not target or p.instance==nil or target.instance==nil or type(p.x)~="number" or type(p.y)~="number" then return nil,"距离未知" end
  if p.instance~=target.instance then return nil,"跨大陆/跨地图" end
  if type(target.x)~="number" or type(target.y)~="number" then return nil,"距离未知" end
  return math.sqrt((p.x-target.x)^2+(p.y-target.y)^2),"sameWorld"
end
function G:Snapshot() self.player=self:Player() end
