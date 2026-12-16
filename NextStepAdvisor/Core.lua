local addon,ns=...
ns.VERSION="0.8.1"
_G.NSA_Main=ns
local C={};ns.Compat=C
function C.Call(fn,...)
  if type(fn)~="function" then return nil end
  local ok,a,b,c,d,e,f,g,h,i,j,k,l,m,n,o,p,q=pcall(fn,...)
  if ok then return a,b,c,d,e,f,g,h,i,j,k,l,m,n,o,p,q end
end

function C.ItemID(x) return tonumber(x) or tonumber(tostring(x):match("item:(%d+)")) end
function C.After(s,f)
 if C_Timer and C_Timer.After then C_Timer.After(s,f);return true end
 return false
end
function ns.Print(...) print("|cff58ddba[NSA]|r",...) end
local function wantLevel(level)
 local mode=ns.db.levelMode or "auto"
 return mode=="on" or (mode=="auto" and level and level>0 and level<60)
end
local function startLevel()
 if ns.levelModule or ns.tried or not wantLevel(UnitLevel("player")) then return end
 if InCombatLockdown and InCombatLockdown() then return end
 ns.tried=true
 local loader=(C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
 local ok,loaded,reason=pcall(loader,"NextStepAdvisor_Leveling")
 if not ok or not loaded or not ns.levelModule then
  ns.Print("练级扩展未加载，请检查 NextStepAdvisor_Leveling 安装和启用状态。",reason or "")
 end
end
local f=CreateFrame("Frame")
for _,e in ipairs({"ADDON_LOADED","PLAYER_LOGIN","PLAYER_ENTERING_WORLD","PLAYER_REGEN_ENABLED","PLAYER_LEVEL_UP"}) do f:RegisterEvent(e) end
f:SetScript("OnEvent",function(_,event,name)
 if event=="ADDON_LOADED" then
  if name~=addon then return end
  if type(NextStepAdvisorDB)~="table" then NextStepAdvisorDB={} end
  ns.db=NextStepAdvisorDB
 elseif not ns.db then return
 elseif event=="PLAYER_LEVEL_UP" then
  if tonumber(name)==60 and ns.levelModule and (ns.db.levelMode or "auto")=="auto" then
   ns.Print("已满级，下次重载自动精简。想保留练级功能可输入 /nsa level on。")
  end
 else startLevel() end
end)
SLASH_NEXTSTEPADVISOR1="/nsa"
SLASH_NEXTSTEPADVISOR2="/nextstep"
SlashCmdList.NEXTSTEPADVISOR=function(msg)
 local cmd=msg:lower():match("^%s*(%S*)")
 if cmd=="level" then
  local mode=msg:lower():match("^%s*level%s+(%S+)%s*$")
  if mode=="auto" or mode=="on" or mode=="off" then
   ns.db.levelMode=mode
   ns.Print("当前角色已设为 "..mode.."，请 /reload 生效。")
  else
   ns.Print("练级模式 "..(ns.db.levelMode or "auto").." · "..(ns.levelModule and "已加载" or "未加载").." · /nsa level auto / on / off")
  end
 elseif cmd=="cd" or cmd=="cooldown" then ns.Cooldowns:PrintAll(true)
 elseif cmd=="save" then
  local ok,d=ns.Snapshot:Capture("manual")
  if ok then ns.Print("装备 "..d.sections.equipment.status.." / 背包 "..d.sections.bags.status.."；/reload 后写入本地。")
  else ns.Print("请等待角色载入。") end
 elseif ns.levelModule and cmd~="info" then ns.levelModule.Command(msg)
 else ns.Print("角色助手 "..ns.VERSION.." · /nsa level 练级模式 · /nsa save 装备背包 · /nsa cd 专业冷却 · /nsacd 团本进度 · /nsar 战斗复盘") end
end
