local addon,ns=...
ns.VERSION="0.8.0"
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
local f=CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent",function(_,event,name)
 if name~=addon then return end
 if type(NextStepAdvisorDB)~="table" then NextStepAdvisorDB={} end
 ns.db=NextStepAdvisorDB
end)
SLASH_NEXTSTEPADVISOR1="/nsa"
SlashCmdList.NEXTSTEPADVISOR=function(msg)
 local cmd=msg:lower():match("^%s*(%S*)")
 if cmd=="cd" or cmd=="cooldown" then ns.Cooldowns:PrintAll(true)
 elseif cmd=="save" then
  local ok,d=ns.Snapshot:Capture("manual")
  if ok then ns.Print("装备 "..d.sections.equipment.status.." / 背包 "..d.sections.bags.status.."；/reload 后写入本地。")
  else ns.Print("请等待角色载入。") end
 else ns.Print("满级版 "..ns.VERSION.." · /nsa save 装备背包 · /nsa cd 专业冷却 · /nsacd 团本进度 · /nsar 战斗复盘") end
end
