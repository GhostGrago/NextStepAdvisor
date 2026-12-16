-- NSA owns all compatibility state; never patch Blizzard tables.
local _,ns=...
local C={}; ns.Compat=C
ns.badItems,ns.pendingItems,ns.requestedItems={},{},{}
function ns.Copy(t)
  if type(t)~="table" then return t end
  local o={}; for k,v in pairs(t) do o[k]=ns.Copy(v) end; return o
end
function C.Call(fn,...)
  if type(fn)~="function" then return nil end
  local ok,a,b,c,d,e,f,g,h,i,j,k,l,m,n,o,p,q=pcall(fn,...)
  if ok then return a,b,c,d,e,f,g,h,i,j,k,l,m,n,o,p,q end
end
function C.Combat() return InCombatLockdown and InCombatLockdown() or false end
function C.Now()
  if type(GetTime)=="function" then return tonumber(GetTime()) or 0 end
  if type(time)=="function" then return tonumber(time()) or 0 end
  return (type(os)=="table" and type(os.time)=="function" and os.time()) or 0
end
function C.Level() return tonumber(UnitLevel("player")) or 1 end
-- 0.7.0: class-aware rules (was hunter-only). Classic class IDs and proficiencies.
local CLASS_ID={WARRIOR=1,PALADIN=2,HUNTER=3,ROGUE=4,PRIEST=5,SHAMAN=7,MAGE=8,WARLOCK=9,DRUID=11}
local CLASS_ZH={WARRIOR="战士",PALADIN="圣骑士",HUNTER="猎人",ROGUE="潜行者",PRIEST="牧师",SHAMAN="萨满祭司",MAGE="法师",WARLOCK="术士",DRUID="德鲁伊"}
local CLASS_EN={WARRIOR="Warrior",PALADIN="Paladin",HUNTER="Hunter",ROGUE="Rogue",PRIEST="Priest",SHAMAN="Shaman",MAGE="Mage",WARLOCK="Warlock",DRUID="Druid"}
local function set(...) local t={}; for _,v in ipairs({...}) do t[v]=true end; return t end
-- Weapon subclasses: 0 1H axe,1 2H axe,2 bow,3 gun,4 1H mace,5 2H mace,6 polearm,7 1H sword,8 2H sword,10 staff,13 fist,15 dagger,16 thrown,18 crossbow,19 wand.
C.CLASS_WEAPONS={
 WARRIOR=set(0,1,2,3,4,5,6,7,8,10,13,15,16,18),PALADIN=set(0,1,4,5,6,7,8),
 HUNTER=set(0,1,2,3,6,7,8,10,13,15,16,18),ROGUE=set(2,3,4,7,13,15,16,18),
 PRIEST=set(4,10,15,19),SHAMAN=set(0,1,4,5,10,13,15),MAGE=set(7,10,15,19),
 WARLOCK=set(7,10,15,19),DRUID=set(4,5,10,13,15)}
-- Armor: best base type (1 cloth,2 leather,3 mail,4 plate), the upgrade at 40, shield, relic subclass.
C.CLASS_ARMOR={
 WARRIOR={max=3,at40=4,shield=true},PALADIN={max=3,at40=4,shield=true,relic=7},
 HUNTER={max=2,at40=3},SHAMAN={max=2,at40=3,shield=true,relic=9},ROGUE={max=2},DRUID={max=2,relic=8},
 PRIEST={max=1},MAGE={max=1},WARLOCK={max=1}}
function C.PlayerClass()
 local _,tok,id=C.Call(UnitClass,"player")
 return tok,tonumber(id) or CLASS_ID[tok or ""]
end
function C.ClassBit() local _,id=C.PlayerClass(); return id and 2^(id-1) or nil end
function C.ClassName() local tok=C.PlayerClass(); return CLASS_ZH[tok or ""] or "本职业" end
-- Does a class label from quest data (zh / en / token / numeric id) name the player's class?
function C.IsMyClass(label)
 local tok,id=C.PlayerClass()
 if not tok then return true end
 if tonumber(label) then return tonumber(label)==id end
 label=tostring(label or "")
 return label==tok or label==CLASS_ZH[tok] or label:lower()==(CLASS_EN[tok] or ""):lower()
end
function C.CanDualWield()
 local tok=C.PlayerClass(); local lvl=C.Level()
 if tok=="ROGUE" then return lvl>=10 end
 if tok=="WARRIOR" or tok=="HUNTER" then return lvl>=20 end
 return false
end
function C.Loaded(n) return C.Call((C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded,n)==true end
function C.Version(n) return C.Call((C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata,n,"Version") or "unknown" end
function C.GetItemInfo(x)
  local id=tonumber(x) or tonumber(tostring(x):match("item:(%d+)"))
  -- Old clients cannot inspect cache presence. Charge the first read against the
  -- same budget, since their GetItemInfo may itself send a data request.
  if id and not (C_Item and C_Item.IsItemDataCachedByID) and not ns.requestedItems[id] then
    if not C.RequestItem(id) then return nil end
  end
  return C.Call((C_Item and C_Item.GetItemInfo) or GetItemInfo,x)
end
function C.GetItemInfoInstant(x) return C.Call((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant,x) end
function C.GetItemStats(x) return C.Call((C_Item and C_Item.GetItemStats) or GetItemStats,x) end
function C.ItemID(x) return tonumber(x) or tonumber(tostring(x):match("item:(%d+)")) end
-- 0.6.1: never runs f synchronously. Returns false when no timer API exists; the
-- caller (Core debounce) then falls back to its own OnUpdate due-time check.
function C.After(s,f)
  if C_Timer and type(C_Timer.After)=="function" then C_Timer.After(s,f); return true end
  return false
end
function C.CompletedSet()
  local cq,set=C_QuestLog or {},{}
  local ids=C.Call(cq.GetAllCompletedQuestIDs)
  if type(ids)=="table" then
    for _,id in ipairs(ids) do if type(id)=="number" then set[id]=true end end
    return set,true
  end
  if type(GetQuestsCompleted)=="function" then
    if pcall(GetQuestsCompleted,set) then return set,true end
  end
  return set,false
end
function C.IsQuestCompleted(id,set)
  id=math.abs(id)
  if set and set[id] then return true end
  local r=C.Call((C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted,id)
  if r~=nil then return not not r end
  if ns.Quests and ns.Quests.completionKnown then return false end
end
function C.ReadQuestLog()
  local cq,out=C_QuestLog or {},{}
  C.logMissing={}
  local modern,legacy=type(cq.GetInfo)=="function",type(GetQuestLogTitle)=="function"
  local n=C.Call(cq.GetNumQuestLogEntries) or C.Call(GetNumQuestLogEntries)
  if not (modern or legacy) or not tonumber(n) then return out,"任务日志 API 不可用" end
  for i=1,n do
    local info=modern and C.Call(cq.GetInfo,i)
    if type(info)=="table" then
      local id=tonumber(info.questID)
      if not info.isHeader and id and id>0 then
        local tag=C.Call(cq.GetQuestTagInfo,id)
        local complete,failed=C.Call(cq.IsComplete,id),C.Call(cq.IsFailed,id)
        -- Presence of C_QuestLog.IsComplete on 1.60 is unverified; degrade to ReadyForTurnIn.
        if complete==nil then complete=C.Call(cq.ReadyForTurnIn,id) end
        out[#out+1]={id=id,title=info.title or tostring(id),level=info.level,group=tonumber(info.suggestedGroup) or 0,
          elite=type(tag)=="table" and tag.isElite or false,complete=complete==true,
          failed=failed==true,statusUnknown=complete==nil or failed==nil,logIndex=i}
      end
    elseif legacy then
      local title,lv,tag,header,_,done,_,id=C.Call(GetQuestLogTitle,i)
      id=tonumber(id) or C.Call(cq.GetQuestIDForLogIndex,i)
      if title and not header and id and id>0 then
        out[#out+1]={id=id,title=title,level=lv,group=0,elite=tag=="Elite" or tag=="精英" or tag=="Dungeon" or tag=="地下城",
          complete=done==1 or done==true,failed=done==-1,logIndex=i}
      end
    end
  end
  if modern then
    for _,method in ipairs({"IsComplete","IsFailed","GetQuestTagInfo"}) do
      if type(cq[method])~="function" then C.logMissing[#C.logMissing+1]="C_QuestLog."..method end
    end
  end
  return out,modern and "C_QuestLog.GetInfo" or "GetQuestLogTitle"
end
-- 0.6.2: objective progress (done,total) or nil when unknown. Modern C_QuestLog first,
-- then the legacy leaderboard API by log index. Read-only, pcall'd.
function C.QuestProgress(id,logIndex)
  local cq=C_QuestLog or {}
  local list=C.Call(cq.GetQuestObjectives,id)
  if type(list)=="table" and #list>0 then
    local done,total=0,0
    for _,o in ipairs(list) do
      if type(o)=="table" then
        local need=tonumber(o.numRequired) or 0
        local have=tonumber(o.numFulfilled) or 0
        if need<=0 then need=1; have=o.finished and 1 or 0 end
        total=total+need; done=done+math.max(0,math.min(have,need))
      end
    end
    if total>0 then return done,total end
  end
  if logIndex and type(GetNumQuestLeaderBoards)=="function" then
    local n=tonumber(C.Call(GetNumQuestLeaderBoards,logIndex))
    if n and n>0 then
      local done,total=0,0
      for i=1,n do
        local text,_,finished=C.Call(GetQuestLogLeaderBoard,i,logIndex)
        local a,b=tostring(text or ""):match("(%d+)%s*/%s*(%d+)")
        a,b=tonumber(a),tonumber(b)
        if a and b and b>0 then total=total+b; done=done+math.min(a,b)
        else total=total+1; done=done+(finished and 1 or 0) end
      end
      if total>0 then return done,total end
    end
  end
  return nil,nil
end
-- 0.6.2: quest-log rewards/choices. Classic reads the selected log entry, so the entry
-- is selected and the previous selection restored. Returns nil when the API is absent.
function C.QuestRewards(id,logIndex)
  if type(GetNumQuestLogRewards)~="function" and type(GetNumQuestLogChoices)~="function" then return nil end
  -- Without selecting the entry the counts could belong to another quest: unknown.
  if not logIndex or type(SelectQuestLogEntry)~="function" then return nil end
  local prev=C.Call(GetQuestLogSelection)
  local selected=pcall(SelectQuestLogEntry,logIndex)
  if not selected then return nil end
  local out,known={},false
  local function read(countFn,infoFn,choice)
    local n=tonumber(C.Call(countFn,id))
    if not n then return end
    known=true
    for i=1,n do
      local name,_,_,quality,usable,itemID=C.Call(infoFn,i,id)
      out[#out+1]={name=name,quality=tonumber(quality) or 1,usable=usable and true or false,itemID=tonumber(itemID),choice=choice}
    end
  end
  read(GetNumQuestLogRewards,GetQuestLogRewardInfo,false)
  read(GetNumQuestLogChoices,GetQuestLogChoiceInfo,true)
  if selected and tonumber(prev) and tonumber(prev)>0 then pcall(SelectQuestLogEntry,prev) end
  if not known then return nil end
  return out
end
-- 0.6.15: the game's own reward XP for a quest in the log (what the quest log shows).
-- Classic reads the selected entry: select it, check the entry is this quest, restore.
function C.QuestLogXP(id,logIndex)
  if type(GetQuestLogRewardXP)~="function" or type(SelectQuestLogEntry)~="function" then return nil end
  logIndex=tonumber(logIndex); if not logIndex or logIndex<=0 then return nil end
  local qid=select(8,C.Call(GetQuestLogTitle,logIndex))
  if tonumber(qid)~=tonumber(id) then return nil end
  local prev=C.Call(GetQuestLogSelection)
  if not pcall(SelectQuestLogEntry,logIndex) then return nil end
  local xp=tonumber(C.Call(GetQuestLogRewardXP))
  if tonumber(prev) and tonumber(prev)>0 then pcall(SelectQuestLogEntry,prev) end
  if xp and xp>0 then return xp end
end
function C.BeginItemBatch() C.itemBudget=math.floor((ns.db and ns.db.maxItemRequests) or 30) end
function C.RequestItem(id)
  id=tonumber(id)
  if not id or ns.badItems[id] or ns.requestedItems[id] or C.Combat() then return false end
  if ns.AdapterGI and ns.AdapterGI:IsMissing(id) then ns.badItems[id]=true; return false end
  if (C.itemBudget or 0)<=0 then return false end
  C.itemBudget=C.itemBudget-1; ns.requestedItems[id]=true; ns.pendingItems[id]=true
  local f=C_Item and C_Item.RequestLoadItemDataByID
  if type(f)=="function" then pcall(f,id) else C.GetItemInfo(id) end
  return true
end
function C.ItemReceived(id,success,event)
  id=tonumber(id)
  if not ns.requestedItems[id] or ns.badItems[id] then return false end
  event=event or "info"
  C.itemEvents=C.itemEvents or {}
  C.itemEvents[id]=C.itemEvents[id] or {}
  if C.itemEvents[id][event] then return false end
  C.itemEvents[id][event]=true
  ns.pendingItems[id]=nil
  if success==false then ns.badItems[id]=true end
  -- Only this item's cached estimate is stale; other items keep their cache.
  if ns.Gear then ns.Gear:InvalidateItem(id) end
  if ns.MarkDirty then ns.MarkDirty("items") end
  return true
end
function C.Adapter(a,globalName,fields)
  function a:IsLoaded() return type(_G[globalName])=="table" or C.Loaded(self.name) end
  if not a.IsReady then function a:IsReady() return type(_G[globalName])=="table" end end
  function a:Available() return self:IsReady() end
  if not a.Invalidate then function a:Invalidate() self.probe=nil end end
  function a:Probe()
    local missing={}; local root=_G[globalName]
    for _,path in ipairs(fields or {}) do
      local t=root
      for key in path:gmatch("[^.]+") do t=type(t)=="table" and rawget(t,key) or nil end
      local leaf=path:match("([^.]+)$")
      local expected=(leaf=="Score" or leaf=="IsStepShown" or leaf=="RegisterOnReady") and "function" or
        (leaf=="isReady" and "boolean" or "table")
      if type(t)~=expected then missing[#missing+1]=path end
    end
    local ready=self:IsReady()
    self.probe={loaded=self:IsLoaded(),ready=ready,ok=ready and #missing==0,version=C.Version(self.name),
      testedVersion=self.testedVersion,missing=missing}
    self.probe.versionMatched=tostring(self.probe.version):gsub("^v","")==tostring(self.testedVersion):gsub("^v","")
    return self.probe
  end
end
