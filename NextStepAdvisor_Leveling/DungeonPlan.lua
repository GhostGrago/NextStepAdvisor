-- 0.6.13: per-dungeon quest plans in chat. Read-only.
-- /nsa fb            list active plans
-- /nsa fb <名字>      show one plan (祖尔法拉克 / zf)
-- /nsa fb done <名字> mark a dungeon as finished (no more reminders)
-- /nsa fb on <名字>   re-activate
-- Also prints the plan automatically when you enter that instance.
local _,ns=...
local C=ns.Compat
local DP={}; ns.DungeonPlan=DP
local TIER={must="|cff33ff33一定要做|r",side="|cffffff00值得顺便接|r",maybe="|cffff9900看情况|r",no="|cff888888做不了/不做|r"}
local ORDER={"must","side","maybe","no"}

local function list() local d=ns.DungeonAdvice; return d and d.dungeons or {} end
local function state()
 if type(ns.db)~="table" then return {} end
 if type(ns.db.dungeonPlanState)~="table" then ns.db.dungeonPlanState={} end
 return ns.db.dungeonPlanState
end
function DP:Status(d)
 local s=state()[d.key]
 if s then return s end
 -- 0.6.18: a plan expires once you out-level it (no manual /nsa fb done needed)
 local lvl=tonumber(C.Call(UnitLevel,"player"))
 if d.maxLevel and lvl and lvl>d.maxLevel then return "done" end
 return d.status or "active"
end
function DP:Find(text)
 text=tostring(text or ""):lower()
 if text=="" then return nil end
 for _,d in ipairs(list()) do
  if d.key==text or d.name==text then return d end
  for _,a in ipairs(d.aliases or {}) do if tostring(a):lower()==text then return d end end
  if d.name:find(text,1,true) then return d end
 end
end
local function questState(id)
 if C.IsQuestCompleted(id) then return "|cff888888已完成|r" end
 local idx=C.Call((C_QuestLog and C_QuestLog.GetLogIndexForQuestID) or GetQuestLogIndexByID,id)
 if tonumber(idx) and idx>0 then return "|cff66ccff日志里有|r" end
 return "|cffaaaaaa未接|r"
end
function DP:Show(d)
 ns.Print("|cffffd100【"..d.name.."】任务计划|r  "..(d.summary or ""))
 if d.before then ns.Print("进本前："..d.before) end
 for _,tier in ipairs(ORDER) do
  for _,q in ipairs(d.quests or {}) do
   if q.tier==tier and not (C.IsQuestCompleted(q.id) and tier~="must") then
    local xp=q.xp and ("，"..q.xp.." 经验") or ""
    ns.Print(TIER[tier].." 《"..q.name.."》（"..questState(q.id)..xp.."）")
    if q.how then ns.Print("   本里："..q.how) end
    if q.turnin then ns.Print("   交给："..q.turnin) end
   end
  end
 end
end
-- UI helpers (main window, 副本 tab)
function DP:Plans()
 local out={}
 for _,d in ipairs(list()) do out[#out+1]={d=d,status=self:Status(d)} end
 return out
end
function DP:SetStatus(key,to)
 state()[key]=(to=="done") and "done" or "active"
 if ns.UI and ns.UI.Refresh then pcall(ns.UI.Refresh,ns.UI) end
end
function DP:Lines(d)
 local out={}
 out[#out+1]={text="|cffffd100【"..d.name.."】|r "..(d.summary or ""),kind="notice"}
 if d.before then out[#out+1]={text="进本前："..d.before} end
 for _,tier in ipairs(ORDER) do
  for _,q in ipairs(d.quests or {}) do
   if q.tier==tier and not (C.IsQuestCompleted(q.id) and tier~="must") then
    local xp=q.xp and ("，"..q.xp.." 经验") or ""
    local tip={"《"..q.name.."》"}
    if q.how then tip[#tip+1]="本里："..q.how end
    if q.turnin then tip[#tip+1]="交给："..q.turnin end
    out[#out+1]={text=TIER[tier].." 《"..q.name.."》（"..questState(q.id)..xp.."）",tip=table.concat(tip,"\n")}
    if q.how then out[#out+1]={text="      "..q.how,tip=table.concat(tip,"\n")} end
    if q.turnin then out[#out+1]={text="      交给："..q.turnin,tip=table.concat(tip,"\n")} end
   end
  end
 end
 return out
end
function DP:ListActive()
 local any=false
 for _,d in ipairs(list()) do
  if self:Status(d)=="active" then
   any=true; ns.Print("待打副本：|cffffd100"..d.name.."|r — "..(d.summary or "").."（/nsa fb "..(d.aliases and d.aliases[1] or d.key).." 查看）")
  end
 end
 if not any then ns.Print("没有待打的副本计划。") end
end
function DP:Command(key,value)
 key=tostring(key or "")
 if key=="" then return self:ListActive() end
 if key=="done" or key=="on" then
  local d=self:Find(value); if not d then ns.Print("找不到副本：",value or "") return end
  state()[d.key]=(key=="done") and "done" or "active"
  ns.Print(d.name,(key=="done") and "已标记为打完，不再提醒。" or "已重新加入提醒。")
  return
 end
 local d=self:Find(key..((value and value~="") and (" "..value) or ""))
 if not d then d=self:Find(key) end
 if d then self:Show(d) else ns.Print("找不到副本：",key) end
end

-- Auto-show when entering the instance; one line at login.
local ev=CreateFrame and CreateFrame("Frame")
if ev then
 pcall(ev.RegisterEvent,ev,"PLAYER_ENTERING_WORLD")
 local shownFor,loginDone
 ev:SetScript("OnEvent",function()
  if not ns.db then return end
  local _,_,_,_,_,_,_,instanceID=C.Call(GetInstanceInfo)
  instanceID=tonumber(instanceID)
  for _,d in ipairs(list()) do
   if d.instanceID==instanceID and DP:Status(d)=="active" then
    if shownFor~=instanceID then shownFor=instanceID; DP:Show(d) end
    return
   end
  end
  shownFor=nil
  if not loginDone then
   loginDone=true
   C.After(10,function()
    for _,d in ipairs(list()) do
     if DP:Status(d)=="active" then
      ns.Print("待打副本：|cffffd100"..d.name.."|r（输入 /nsa fb "..(d.aliases and d.aliases[1] or d.key).." 看要接哪些任务）")
     end
    end
   end)
  end
 end)
end
