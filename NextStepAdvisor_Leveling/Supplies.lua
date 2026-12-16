-- Event-driven, bounded bag reads outside combat. Cached warnings only in combat.
local _,ns=...
local C=ns.Compat
local S={warnings={},scans=0}; ns.Supplies=S
local function slots(bag)
 return tonumber(C.Call((C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots,bag))
end
local function item(bag,slot)
 local info,count=C.Call((C_Container and C_Container.GetContainerItemInfo) or GetContainerItemInfo,bag,slot)
 if type(info)=="table" then return info.itemID or C.ItemID(info.hyperlink),tonumber(info.stackCount) end
 local id=C.Call(GetContainerItemID,bag,slot)
 if not id then id=C.ItemID(C.Call(GetContainerItemLink,bag,slot)) end
 return id,tonumber(count)
end
-- Our own keyword list per hunter-pet diet (public food categories, zh + en tokens).
-- A diet string from the client is matched by *containment*, never full-line equality.
local DIET_WORDS={
 {keys={"meat","肉"},words={"肉","meat","steak","jerky","ribs","haunch","flank","chop","sausage","香肠","排骨"}},
 {keys={"fish","鱼"},words={"鱼","fish","snapper","salmon","trout","eel","鳗","虾","蟹","蚌","clam","crab"}},
 {keys={"bread","面包"},words={"面包","bread","饼","馒头","bun","loaf","muffin","biscuit","cracker","糕"}},
 {keys={"cheese","奶酪","乳酪"},words={"奶酪","乳酪","cheese","cheddar","brie"}},
 {keys={"fruit","水果"},words={"果","fruit","apple","banana","melon","berry","peach","pear","瓜","莓","桃","梨","蕉"}},
 {keys={"fungus","蘑菇","真菌"},words={"菇","蘑","蕈","fungus","mushroom","morel"}},
}
-- Drinks are never pet food (water/juice/milk/alcohol), even if a word above matches.
local DRINK={"水","汁","牛奶","酒","茶","water","juice","milk","ale","wine","grog","tea","drink"}
local function has(text,words)
 for _,w in ipairs(words) do if text:find(w,1,true) then return true end end
 return false
end
function S:DietWords(diets)
 local words,seen={},{}
 local function put(w) if type(w)=="string" and w~="" and not seen[w] then seen[w]=true; words[#words+1]=w end end
 for _,diet in ipairs(diets or {}) do
  if type(diet)=="string" and diet~="" then
   local low=diet:lower(); put(low)
   for _,g in ipairs(DIET_WORDS) do
    if has(low,g.keys) then for _,w in ipairs(g.words) do put(w) end end
   end
  end
 end
 return words
end
-- Pet diet: C_PetInfo.GetPetFoodTypes() returns a table on this client
-- (EllesmereUIUnitFrames\EUI_UnitFrames_ForeverExtras.lua:60-62); the classic global
-- GetPetFoodTypes() (varargs) is a fallback. Empty -> diet unknown.
function S:Diets()
 local out={}
 local api=C_PetInfo and C_PetInfo.GetPetFoodTypes
 if type(api)=="function" then
  local t=C.Call(api)
  if type(t)=="table" then for _,v in ipairs(t) do out[#out+1]=v end end
 end
 if #out==0 and type(GetPetFoodTypes)=="function" then
  local ok,a,b,c,d,e,f=pcall(GetPetFoodTypes)
  if ok then for _,v in ipairs({a,b,c,d,e,f}) do out[#out+1]=v end end
 end
 return out
end
-- true = compatible with the current diet; false = not; nil = item data not cached yet.
-- Water, player-only drinks and unmatched items are simply not counted; they never
-- suppress the warning. Results are cached per itemID+diet (tooltip scans included).
function S:IsPetFood(id,bag,slot,diets,words)
 if ns.db.petFoodIDs[id]==true then return true end
 words=words or self:DietWords(diets)
 local dietKey=table.concat(words,"/")
 self.foodCache=self.foodCache or {}
 local key=tostring(id).."|"..dietKey
 local hit=self.foodCache[key]
 if hit~=nil then return hit end
 local result
 -- Optional API; not observed on this client. pcall'd and only trusted when it answers.
 local ft=C.Call(GetItemFoodType,id)
 if type(ft)=="string" and ft~="" and has(ft:lower(),words) then result=true end
 if result==nil then
  local name,_,_,_,_,_,_,_,_,_,_,class=C.GetItemInfo(id)
  if not name then return nil end
  local low=tostring(name):lower()
  if class~=nil and class~=0 and class~=7 then result=false
  elseif has(low,DRINK) then result=false
  elseif has(low,words) then result=true
  else
   result=false
   if not self.tip and GameTooltip and CreateFrame then
    self.tip=CreateFrame("GameTooltip","NextStepAdvisorSupplyTooltip",UIParent,"GameTooltipTemplate")
   end
   local tip=self.tip
   if tip and tip.SetBagItem and bag and slot then
    tip:SetOwner(UIParent,"ANCHOR_NONE"); tip:ClearLines(); tip:SetBagItem(bag,slot)
    for i=2,math.min(tonumber(tip:NumLines()) or 0,8) do
     local line=_G["NextStepAdvisorSupplyTooltipTextLeft"..i]
     local text=line and line.GetText and line:GetText()
     if type(text)=="string" and has(text:lower(),words) and not has(text:lower(),DRINK) then result=true; break end
    end
    tip:Hide()
   end
  end
 end
 self.foodCache[key]=result
 return result
end
function S:Vendor(itemIDs)
 local db=ns.AdapterQuestie:Module("QuestieDB","QueryItemSingle")
 local npcs=ns.AdapterQuestie:Module("QuestieDB","QueryNPCSingle")
 local zones=ns.AdapterQuestie:Module("ZoneDB","GetUiMapIdByAreaId")
 if not (db and npcs and zones) then return nil end
 local best,bestDistance,seen=nil,nil,{}
 local faction=C.Call(UnitFactionGroup,"player"); local count=0
 for _,id in ipairs(itemIDs) do
  local vendors=C.Call(db.QueryItemSingle,id,"vendors")
  for _,npc in ipairs(type(vendors)=="table" and vendors or {}) do
   if not seen[npc] and count<16 then
    seen[npc]=true; count=count+1
    local side=C.Call(npcs.QueryNPCSingle,npc,"friendlyToFaction")
    if not ((side=="A" and faction=="Horde") or (side=="H" and faction=="Alliance")) then
     local spawns=C.Call(npcs.QueryNPCSingle,npc,"spawns"); local reads=0
     for area,points in pairs(type(spawns)=="table" and spawns or {}) do
      local map=C.Call(zones.GetUiMapIdByAreaId,zones,area)
      for _,xy in ipairs(type(points)=="table" and points or {}) do
       reads=reads+1
       if reads<=64 and type(xy)=="table" and tonumber(xy[1]) and tonumber(xy[2]) then
        local p=ns.Geo:FromMap(map,xy[1]/100,xy[2]/100)
        local distance=ns.Geo:Distance(p)
        if distance and distance<=ns.db.vendorYards and (not bestDistance or distance<bestDistance) then
         local info=C.Call(C_Map and C_Map.GetMapInfo,map)
         best={npc=C.Call(npcs.QueryNPCSingle,npc,"name") or ("NPC "..npc),zone=type(info)=="table" and info.name or ("区域 "..area),distance=distance}
         bestDistance=distance
        end
       end
      end
     end
    end
   end
  end
 end
 return best
end
function S:Refresh()
 if C.Combat() then return self.warnings end
 self.scans=self.scans+1; self.warnings={}
 if not ns.isHunter then return self.warnings end
 local ammoID=C.Call(GetInventoryItemID,"player",0)
 local ammo=ammoID and tonumber(C.Call((C_Item and C_Item.GetItemCount) or GetItemCount,ammoID,false))
 if ammo==nil and ammoID then ammo=tonumber(C.Call(GetInventoryItemCount,"player",0)) end
 if not ammoID then
  local ranged=C.Call(GetInventoryItemID,"player",18)
  local _,_,_,_,_,class,sub=C.GetItemInfoInstant(ranged)
  if class==2 and (sub==2 or sub==3 or sub==18) then ammo=0 end
 end
 local hasPet=not not C.Call(UnitExists,"pet")
 local diets=hasPet and self:Diets() or {}
 local pet=hasPet and #diets>0
 self.dietUnknown=hasPet and #diets==0 or nil -- honest: no diet => no pet-food line
 local words=pet and self:DietWords(diets) or nil
 local food,free,bagsKnown,foodID=0,0,false,nil
 local pendingFood=0
 for bag=0,4 do
  local n=slots(bag)
  if n then
   local remaining,family=C.Call((C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots,bag)
   if type(remaining)=="number" and (family==nil or family==0) then free=free+remaining; bagsKnown=true end
   for slot=1,math.min(n,100) do
    local id,count=item(bag,slot)
    if id and pet then
     local edible=self:IsPetFood(id,bag,slot,diets,words)
     if edible then food=food+(count or 1); foodID=foodID or id
     elseif edible==nil then pendingFood=pendingFood+1 end
    end
   end
  end
 end
 self.ammo,self.food,self.free=ammo,pet and food or nil,bagsKnown and free or nil
 self.pendingFood=pendingFood
 local function warn(kind,text,short,ids)
  local v=self:Vendor(ids); local tip=text
  if v then tip=tip..("\n补给：%s / %s / 约%.0f码"):format(v.npc,v.zone,v.distance) end
  self.warnings[#self.warnings+1]={kind=kind,text=text,short=short,tooltip=tip,vendor=v}
 end
 if ammo and ammo<ns.db.ammoThreshold then warn("ammo","弹药不足："..ammo,"弹药 "..ammo,{ammoID}) end
 if pet and food<ns.db.petFoodThreshold then
  warn("food","宠物食物不足："..food..(pendingFood>0 and "（另有 "..pendingFood.." 格物品信息未缓存）" or ""),"宠物食物 "..food,{foodID})
 end
 if bagsKnown and self.free and self.free<=ns.db.bagFreeThreshold then warn("bags","背包将满：剩 "..free.." 格","背包剩 "..free,{ammoID or foodID}) end
 return self.warnings
end
-- One merged line, e.g. "弹药 120 · 背包剩 2"; nil when there is nothing to warn.
function S:Line()
 local parts,tips={},{}
 for _,w in ipairs(self.warnings or {}) do parts[#parts+1]=w.short or w.text; tips[#tips+1]=w.tooltip or w.text end
 if #parts==0 then return nil end
 return table.concat(parts," · "),table.concat(tips,"\n")
end
