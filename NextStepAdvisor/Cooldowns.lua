-- 0.6.12: profession cooldown timers (Salt Shaker, Transmute: Arcanite).
-- Read-only: records when the player uses them, reads live cooldown APIs when available,
-- prints status in chat at login and announces in chat when one becomes ready. Local SV only.
local _,ns=...
local C=ns.Compat
local CD={}; ns.Cooldowns=CD

-- spell = the cast that starts the cooldown; item = tool item (nil for trade-skill spells)
CD.list={
 {key="salt",name="筛盐器",spell=19566,item=15846,dur=255571,hint="精炼石中盐"},
 {key="arcanite",name="奥金转化",spell=17187,dur=169171,hint="奥金锭"},
}
local bySpell={}; for _,e in ipairs(CD.list) do bySpell[e.spell]=e end

local function now() return tonumber((C.Call(GetServerTime))) or tonumber((C.Call(time))) or 0 end
local function store()
 if type(ns.db)~="table" then return nil end
 if type(ns.db.cooldowns)~="table" then ns.db.cooldowns={} end
 return ns.db.cooldowns
end
local function fmt(sec)
 sec=math.max(0,math.floor(sec))
 local d=math.floor(sec/86400); local h=math.floor(sec%86400/3600); local m=math.floor(sec%3600/60)
 if d>0 then return d.."天"..h.."小时"..m.."分" elseif h>0 then return h.."小时"..m.."分" else return m.."分" end
end

-- Live remaining seconds from the client, or nil if the client cannot tell.
local function hidden(v)
 return type(issecretvalue)=="function" and issecretvalue(v)
end
local function liveRemaining(e)
 local start,duration
 if e.item then
  local fn=(C_Container and C_Container.GetItemCooldown) or GetItemCooldown
  start,duration=C.Call(fn,e.item)
  if hidden(start) or hidden(duration) then return nil end
  local have=tonumber((C.Call(GetItemCount,e.item))) or 0
  if not (tonumber(duration) and duration>2) then
   -- 0 duration is only trustworthy when the tool is in the bags.
   if have>0 then return 0 end
   return nil
  end
 else
  local known=C.Call(IsPlayerSpell,e.spell) or C.Call(IsSpellKnown,e.spell)
  if not known then return nil end
  if C_Spell and C_Spell.GetSpellCooldown then
   local info=C.Call(C_Spell.GetSpellCooldown,e.spell)
   if type(info)=="table" then start,duration=info.startTime,info.duration end
  end
  if hidden(start) or hidden(duration) then return nil end
  if start==nil then start,duration=C.Call(GetSpellCooldown,e.spell) end
  if hidden(start) or hidden(duration) or not tonumber(duration) then return nil end
  if duration<=2 then return 0 end
 end
 local t=tonumber((C.Call(GetTime))) or 0
 local rem=(start+duration)-t
 -- 0.7.1: a cooldown started before the PC's uptime counter wrapped (or before a reboot)
 -- reports start one 2^32 ms (~49.7 days) too late; remaining can never exceed duration.
 local WRAP=2^32/1000
 local n=0
 while rem>duration+60 and n<4 do rem=rem-WRAP; n=n+1 end
 if rem>duration+60 then return nil end
 return math.max(0,rem)
end

-- Returns state table {known, readyAt, source}
-- 0.7.2: the old one-time seed (used=1795428300) was written into every character's save,
-- so a character that never learned the profession showed a fake timer. Drop it unless live data exists.
local SEED_USED=1795428300
function CD:State(e)
 local s=store(); local rec=s and s[e.key]
 local ok,live=pcall(liveRemaining,e)
 if not ok then live=nil end
 if live==nil and type(rec)=="table" and tonumber(rec.used)==SEED_USED then s[e.key]=nil; rec=nil end
 -- 0.6.17: right after a cast the API can still report 0 for a moment; a fresh use record wins.
 if live==0 and type(rec)=="table" and tonumber(rec.used) and now()-rec.used<15 and tonumber(rec.readyAt) and rec.readyAt>now() then
  return {known=true,readyAt=rec.readyAt,source="record"}
 end
 if live~=nil then
  local at=now()+live
  if s then s[e.key]={readyAt=at,checked=now(),source="live"} end
  return {known=true,readyAt=at,source="live"}
 end
 if type(rec)=="table" and tonumber(rec.readyAt) then
  return {known=true,readyAt=rec.readyAt,source=rec.source or "record"}
 end
 return {known=false}
end

function CD:Line(e)
 local st=self:State(e)
 -- 0.7.2: not learned / never used on this character -> say nothing about it.
 if not st.known then return nil end
 local left=st.readyAt-now()
 if left<=0 then return e.name..": |cff33ff33可以做了！|r（"..e.hint.."）" end
 local tag=(st.source=="live") and "" or "（按上次使用推算）"
 local clock=C.Call(date,"%m-%d %H:%M",math.floor(st.readyAt))
 return e.name..": |cffffcc00还剩 "..fmt(left).."|r"..(clock and ("（"..clock.." 好）") or "")..tag
end

function CD:Summary()
 local out={}
 for _,e in ipairs(self.list) do
  local st=self:State(e)
  if st.known then
   out[e.key]={name=e.name,known=true,readyAt=st.readyAt,source=st.source,
    readyNow=(st.readyAt-now())<=0 or nil}
  end
 end
 return out
end

function CD:KnownList()
 local out={}
 for _,e in ipairs(self.list) do if self:State(e).known then out[#out+1]=e end end
 return out
end

function CD:PrintAll(explicit)
 local n=0
 for _,e in ipairs(self.list) do local l=self:Line(e); if l then ns.Print(l); n=n+1 end end
 if n==0 and explicit then ns.Print("这个角色没有学会或用过筛盐器、奥金转化。") end
end

-- Ready announcements ----------------------------------------------------------
local wasReady={}
function CD:CheckReady(silent)
 for _,e in ipairs(self.list) do
  local st=self:State(e)
  local ready=st.known and (st.readyAt-now())<=0
  if ready and wasReady[e.key]==false and not silent then
   ns.Print("|cff33ff33"..e.name.."冷却好了，可以做"..e.hint.."了。|r")
  end
  if st.known then wasReady[e.key]=ready end
 end
end

-- Events -----------------------------------------------------------------------
local ev=CreateFrame and CreateFrame("Frame")
if ev then
 for _,name in ipairs({"PLAYER_LOGIN","UNIT_SPELLCAST_SUCCEEDED","BAG_UPDATE_COOLDOWN","SPELL_UPDATE_COOLDOWN"}) do
  pcall(ev.RegisterEvent,ev,name)
 end
 local acc=0
 ev:SetScript("OnEvent",function(_,event,unit,_,spellID)
  if not ns.db then return end
  if event=="UNIT_SPELLCAST_SUCCEEDED" then
   local e=unit=="player" and bySpell[tonumber(spellID) or 0]
   if e then local s=store(); if s then s[e.key]={readyAt=now()+e.dur,used=now(),source="record"} end end
  end
  if event=="PLAYER_LOGIN" then
   CD:CheckReady(true)
   if not C.After(8,function() CD:PrintAll() end) then CD:PrintAll() end
  end
 end)
 ev:SetScript("OnUpdate",function(_,dt)
  acc=acc+(tonumber(dt) or 0); if acc<30 then return end; acc=0
  if ns.db then
   CD:CheckReady(false)
  end
 end)
end