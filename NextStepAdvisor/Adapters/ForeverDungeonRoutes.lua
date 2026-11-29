local _,ns=...
local C=ns.Compat
local A={name="ForeverDungeonRoutes",testedVersion="1.0.14"}; ns.AdapterFDR=A
function A:IsReady() return type(ForeverDungeonRoutes)=="table" and type(ForeverDungeonRoutes.Dungeons)=="table" end
C.Adapter(A,"ForeverDungeonRoutes",{"Dungeons","Entrances"})
function A:Read()
  if not self:IsReady() then return {} end
  local out={}; local root=ForeverDungeonRoutes
  for _,d in ipairs(root.Dungeons) do
    if not d.raid then
      local keys,shared=ns.DungeonKeys:Resolve(d.key,d.instanceID)
      if not keys then ns.DungeonKeys:Unknown(self.name,d.key) else
        for _,key in ipairs(keys) do
          local e=root.Entrances and root.Entrances[d.key]
          -- ForeverDungeonRoutes\Entrance.lua:12-16 DR:GetEntranceZone(key) (map name of the entrance).
          local zone=type(root.GetEntranceZone)=="function" and C.Call(root.GetEntranceZone,root,d.key) or nil
          out[#out+1]={key=key,name=d.nameCN or d.name,lo=d.levels and d.levels[1],hi=d.levels and d.levels[2],
            entrance=type(e)=="table" and {map=e.map,x=e.x,y=e.y,zone=type(zone)=="string" and zone or nil} or nil,shared=shared,source=self.name}
        end
      end
    end
  end
  return out
end
