-- Display-only gear estimates. 0.6.0 (Kai): estimates come ONLY from a loaded
-- GearInsight_Forever at runtime (SpecGear.Score via pcall). Without GearInsight
-- there is no estimate at all. NSA ships no stat-weight table and no scoring formula.
local _,ns=...
local C=ns.Compat
local Gear={cache={}}; ns.Gear=Gear
Gear.SLOTS={INVTYPE_HEAD={1},INVTYPE_NECK={2},INVTYPE_SHOULDER={3},INVTYPE_CHEST={5},INVTYPE_ROBE={5},
 INVTYPE_WAIST={6},INVTYPE_LEGS={7},INVTYPE_FEET={8},INVTYPE_WRIST={9},INVTYPE_HAND={10},
 INVTYPE_FINGER={11,12},INVTYPE_TRINKET={13,14},INVTYPE_CLOAK={15},INVTYPE_WEAPON={16,17},
 INVTYPE_WEAPONMAINHAND={16},INVTYPE_WEAPONOFFHAND={17},INVTYPE_HOLDABLE={17},INVTYPE_2HWEAPON={16},
 INVTYPE_RANGED={18},INVTYPE_RANGEDRIGHT={18},INVTYPE_THROWN={18}}
Gear.SLOT_NAME={[1]="头部",[2]="颈部",[3]="肩部",[5]="胸部",[6]="腰部",[7]="腿部",[8]="脚",
 [9]="手腕",[10]="手",[11]="戒指",[12]="戒指",[13]="饰品",[14]="饰品",[15]="背部",[16]="主手",[17]="副手",[18]="远程"}
-- 0.7.0: usable item classes come from the player's class (C.CLASS_WEAPONS / C.CLASS_ARMOR).
function Gear:Invalidate() self.cache={} end
-- Only the entries for one item ID (GET_ITEM_INFO_RECEIVED).
function Gear:InvalidateItem(id)
 id=tonumber(id); if not id then return end
 local prefix=id..":"
 for key in pairs(self.cache) do if key:sub(1,#prefix)==prefix then self.cache[key]=nil end end
end
function Gear:Available() return ns.AdapterGI:CanScore() end
function Gear:Source()
 if self:Available() then return "GearInsight（运行时）" end
 return "未加载 GearInsight：不显示装备估算"
end
function Gear:CanUse(cls,sub,loc)
 local tok=C.PlayerClass()
 local W=C.CLASS_WEAPONS[tok or ""] or C.CLASS_WEAPONS.HUNTER
 local A=C.CLASS_ARMOR[tok or ""] or C.CLASS_ARMOR.HUNTER
 if cls==2 then return W[sub]==true end
 if cls~=4 then return false end
 if loc=="INVTYPE_CLOAK" or loc=="INVTYPE_NECK" or loc=="INVTYPE_FINGER" or loc=="INVTYPE_TRINKET" then return true end
 if sub==0 then return true end
 if sub==6 then return A.shield==true end
 if sub>=7 then return A.relic==sub end
 local max=A.max; if A.at40 and C.Level()>=40 then max=A.at40 end
 return sub>=1 and sub<=max
end
function Gear:Score(item,slot)
 local id=C.ItemID(item)
 if not id then return nil,"pending" end
 if ns.badItems[id] or ns.AdapterGI:IsMissing(id) then return nil,"failed" end
 if not self:Available() then return nil,"no-gi" end
 local _,_,_,loc=C.GetItemInfoInstant(item)
 local slotName=slot or self.SLOT_NAME[(self.SLOTS[loc] or {})[1]]
 local key=id..":"..C.Level()..":"..tostring(slotName)
 local hit=self.cache[key]
 if hit~=nil then return hit,"GearInsight" end
 local score=ns.AdapterGI:Score(id,slotName)
 if score==nil then C.RequestItem(id); return nil,"pending" end
 self.cache[key]=score
 return score,"GearInsight"
end
function Gear:EquippedScores()
 local out,pending={},0
 if not self:Available() then return out,0 end
 for slot=1,18 do
  local id=C.Call(GetInventoryItemID,"player",slot)
  local link=C.Call(GetInventoryItemLink,"player",slot)
  local occupied=id~=nil or link~=nil
  if not occupied then out[slot]={status="empty",score=0,occupied=false} else
   id=id or C.ItemID(link)
   local score,note=self:Score(id or link,self.SLOT_NAME[slot])
   local _,_,_,loc=C.GetItemInfoInstant(link or id)
   local status=(score==nil or not loc) and "pending" or "occupied"
   if status=="pending" then pending=pending+1; C.RequestItem(id) end
   out[slot]={status=status,score=score,occupied=true,id=id,loc=loc,note=note}
  end
 end
 return out,pending
end
function Gear:Upgrade(id,eq,required)
 if not self:Available() then return nil,"no-gi" end
 if ns.badItems[id] or ns.AdapterGI:IsMissing(id) then return nil,"failed" end
 local _,_,_,loc,_,cls,sub=C.GetItemInfoInstant(id)
 if not loc then C.RequestItem(id); return nil,"pending" end
 local slots=self.SLOTS[loc]
 if not slots then return nil,"not-equip" end
 if not self:CanUse(cls,sub,loc) then return nil,"unusable" end
 if C_Item and C_Item.IsItemDataCachedByID and C.Call(C_Item.IsItemDataCachedByID,id)==false then C.RequestItem(id); return nil,"pending" end
 local name,_,_,_,req=C.GetItemInfo(id)
 if not name then C.RequestItem(id); return nil,"pending" end
 if math.max(tonumber(required) or 0,tonumber(req) or 0)>C.Level() then return nil,"later" end
 eq=eq or {}
 local mh,oh=eq[16],eq[17]
 local current,target,sc
 local function known(s) return s and s.status~="pending" and s.score~=nil end
 if loc=="INVTYPE_2HWEAPON" then
  if not known(mh) or not known(oh) then return nil,"pending" end
  current=mh.score+oh.score; target="weapon-set"; sc=self:Score(id,"主手")
 elseif loc=="INVTYPE_WEAPON" or loc=="INVTYPE_WEAPONMAINHAND" or loc=="INVTYPE_WEAPONOFFHAND" or loc=="INVTYPE_HOLDABLE" then
  if not known(mh) or not known(oh) then return nil,"pending" end
  current=mh.score+oh.score; target="weapon-set"
  local mainScore=self:Score(id,"主手"); local offScore=self:Score(id,"副手")
  if mainScore==nil or offScore==nil then return nil,"pending" end
  local best=-math.huge
  if loc~="INVTYPE_WEAPONOFFHAND" and loc~="INVTYPE_HOLDABLE" then best=mainScore+(mh.loc=="INVTYPE_2HWEAPON" and 0 or oh.score) end
  -- Dual wield by class (rogue 10, warrior/hunter 20); proficiency is not inferred from score.
  if C.CanDualWield() and loc~="INVTYPE_WEAPONMAINHAND" and mh.loc~="INVTYPE_2HWEAPON" then best=math.max(best,mh.score+offScore) end
  if best==-math.huge then return nil,"configuration" end
  sc=best
 else
  for _,slot in ipairs(slots) do
   local e=eq[slot]
   if not known(e) then return nil,"pending" end
   if current==nil or e.score<current then current=e.score; target=slot end
  end
  sc=self:Score(id,self.SLOT_NAME[slots[1]])
 end
 if sc==nil then return nil,"pending" end
 local delta=sc-current
 return delta,current>0 and delta/current*100 or nil,target,self.SLOT_NAME[slots[1]]
end
