local _,ns=...
local C=ns.Compat
local S={};ns.Snapshot=S
local function num(x) return tonumber(x) end
function S:ReadBags()
 local out={}
 local numSlots=(C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
 local itemInfo=(C_Container and C_Container.GetContainerItemInfo) or GetContainerItemInfo
 for bag=0,4 do
  local n=num(C.Call(numSlots,bag)) or 0
  if bag==0 and (n<=0 or not itemInfo) then error("backpack unavailable") end
  for slot=1,math.min(n,40) do
   local info,count,_,quality,_,_,link=C.Call(itemInfo,bag,slot)
   local id,stack
   if type(info)=="table" then
    id=info.itemID or C.ItemID(info.hyperlink); stack=tonumber(info.stackCount)
    link=info.hyperlink; quality=info.quality
   else
    id=C.Call(GetContainerItemID,bag,slot) or C.ItemID(link); stack=tonumber(count)
   end
   if id then
    local e={bag=bag,slot=slot,id=num(id),count=stack or 1,quality=tonumber(quality)}
    e.name=link and tostring(link):match("%[(.-)%]") or nil
    local _,_,_,_,_,_,_,_,_,_,_,classID=C.Call(GetItemInfo,id)
    e.classID=tonumber(classID)
    out[#out+1]=e
   end
  end
 end
 return out
end
function S:Capture(reason)
 if not ns.db then return false end
 local guid=UnitGUID("player")
 if not guid then return false end
 local _,class=UnitClass("player")
 local data={schemaVersion=3,addonVersion=ns.VERSION,capturedAt=GetServerTime(),reason=reason,
  player={guid=guid,name=UnitName("player"),realm=GetRealmName(),class=class,level=UnitLevel("player"),
          zone=GetZoneText(),subzone=GetSubZoneText()},sections={},equipment={}}
 local prior=ns.db.analysisSnapshot
 if not (prior and prior.player and data.player.guid and prior.player.guid==data.player.guid) then prior=nil end
 local function section(key,read)
  local ok=pcall(read)
  local rows=data[key]
  if ok and type(rows)=="table" and (#rows>0 or not (reason=="logout" and prior and prior[key] and #prior[key]>0)) then
   data.sections[key]={status="fresh",at=data.capturedAt}
   return
  end
  local old=prior and prior[key]
  local meta=prior and prior.sections and prior.sections[key]
  local at=prior and (prior[key.."KeptFrom"] or prior.capturedAt)
  if meta then at=meta.at end
  if not at then old=nil end
  data[key]=old or {}
  data[key.."Unknown"]=true
  data[key.."KeptFrom"]=old and at or nil
  data.sections[key]={status=old and "retained" or "unavailable",at=old and at or nil}
 end
 section("equipment",function()
 for slot=1,19 do
  local id=num(C.Call(GetInventoryItemID,"player",slot))
  if id then data.equipment[#data.equipment+1]={slot=slot,id=id,link=C.Call(GetInventoryItemLink,"player",slot)} end
 end
 if #data.equipment==0 and data.player.level==60 then error("no inventory") end
 end)
 section("bags",function()
  data.bags=self:ReadBags()
 end)

 data.cooldowns=C.Call(ns.Cooldowns.Summary,ns.Cooldowns)
 ns.db.analysisSequence=(tonumber(ns.db.analysisSequence) or 0)+1
 data.sequence=ns.db.analysisSequence
 ns.db.analysisSnapshot=data
 return true,data
end
local f=CreateFrame("Frame")
for _,e in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_LOGOUT","PLAYER_EQUIPMENT_CHANGED","BAG_UPDATE_DELAYED","ZONE_CHANGED_NEW_AREA","ENCOUNTER_END"}) do
 f:RegisterEvent(e)
end
local queued=false
local function refresh() queued=false;S:Capture("refresh") end
f:SetScript("OnEvent",function(_,event,id,name,diff,size,success)
 if not ns.db then return end
 if event=="PLAYER_LOGOUT" then S:Capture("logout");return end
 if event=="ENCOUNTER_END" then
  local h=ns.db.observedEncounters or {}
  local _,_,_,_,_,_,_,iid=GetInstanceInfo()
  h[#h+1]={at=GetServerTime(),encounterID=id,name=name,difficulty=diff,groupSize=size,
     success=success==1 or success==true,instanceID=iid,source="ENCOUNTER_END"}
  while #h>100 do table.remove(h,1) end
  ns.db.observedEncounters=h
 end
 if not queued then queued=true;if not C.After(1,refresh) then refresh() end end
end)
