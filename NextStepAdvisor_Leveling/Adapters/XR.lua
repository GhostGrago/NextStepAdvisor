local _,ns=...
local A={name="XR_DungeonGuide",testedVersion="98.19"}; ns.AdapterXR=A
function A:IsReady() return type(XR_DGDB)=="table" and type(XR_DGDB.items)=="table" end
ns.Compat.Adapter(A,"XR_DGDB",{"items"})
function A:ItemName(id)
  local it=self:IsReady() and XR_DGDB.items[id]
  return type(it)=="table" and it.n or nil
end
