local addonName,ns=...
local parent=assert(_G.NSA_Main)
ns.Cooldowns=parent.Cooldowns
local C=ns.Compat
ns.defaults={
 lastTab="advice",dungeonPrompt=true,minimap={angle=220,hide=false},frame={},sections={tasks_turnin=true,tasks_now=true,tasks_details=false,top3=true,turnins=false,inprogress=false,rxp=false,dungeons=false,dungeonPrompt=false,onroute=false,corrections=false},groupPenalty=0.20,maxDungeonsInTop3=1,reserveRXP=true,
 -- 0.6.2: Kai is on the dungeon pack and plans to group -> dungeon quests stay 保留.
 groupIntent=true,abandonLog={},
 -- 0.6.3: RXP 跳步提示 on the current + next few RXP steps (hints only; never auto-advances).
 rxpSkipHints=true,telemetryEnabled=true,
 rxpLookahead=25,rxpLookbehind=15,rxpRawScanLimit=250,xpNotAcceptedMul=0.5,xpInProgressMul=0.7,xpTurninMul=1,
 highValueXP=1500,maxItemRequests=30,dungeonBelow=5,dungeonAbove=3,loadGIPlan=false,nativeQuestXP=true,questieXPScale=2,
 nearbyYards=500,rxpNearSteps=2,onRouteSteps=3,questLogWarn=18,hideHostileDungeons=false,
 routeWalkWeight=2,routeFlyWeight=1,routeBoatWeight=3,arrowAutoNext=true,arrowArriveYards=30,
 overlay={show=false,locked=false,scale=1,opacity=0.82,hideInCombat=false,width=320,height=180,p="CENTER",rp="CENTER",x=300,y=80},
 arrow=false,dungeonNotified={},petFoodIDs={},ammoThreshold=200,petFoodThreshold=5,bagFreeThreshold=3,vendorYards=3000,
 debug=false
}
ns.VERSION=parent.VERSION
-- Values entered as whole percents (e.g. 20) are stored as fractions (0.2).
ns.PERCENT_KEYS={groupPenalty=true,xpNotAcceptedMul=true,xpInProgressMul=true,xpTurninMul=true}
ns.dirty={all=true}
ns.adapters={ns.AdapterDF,ns.AdapterGI,ns.AdapterFDR,ns.AdapterQuestie,ns.AdapterRXP,ns.AdapterXR,ns.AdapterPawn}
function ns.Print(...) print("|cff33ff99[下一步建议]|r",...) end
function ns.Debug(...) if ns.db and ns.db.debug then ns.Print(...) end end
local function defaults(src,dst)
 for k,v in pairs(src) do
  if type(v)=="table" then
   if type(dst[k])~="table" then dst[k]={} end
   defaults(v,dst[k])
  elseif type(dst[k])~=type(v) then dst[k]=v end
 end
end
local ranges={groupPenalty={0,1},maxDungeonsInTop3={0,3},rxpLookahead={1,100},rxpLookbehind={0,100},
 rxpRawScanLimit={25,1000},xpNotAcceptedMul={0,1},xpInProgressMul={0,1},xpTurninMul={0,1},
 highValueXP={0,1000000},maxItemRequests={1,100},dungeonBelow={0,20},dungeonAbove={0,20},nearbyYards={0,5000},rxpNearSteps={0,10},ammoThreshold={0,10000},petFoodThreshold={0,200},bagFreeThreshold={0,100},vendorYards={0,20000},
 onRouteSteps={0,20},questLogWarn={1,25},routeWalkWeight={0.5,10},routeFlyWeight={0.5,10},routeBoatWeight={0.5,10},arrowArriveYards={5,200}}
ns.ranges=ranges
-- 20 means 20%: values above 1 for percent keys are whole percents.
function ns.NormalizePercent(key,v)
 v=tonumber(v)
 if v and ns.PERCENT_KEYS[key] and v>1 then v=v/100 end
 return v
end
function ns.ValidateSettings()
 defaults(ns.defaults,ns.db)
 for k,r in pairs(ranges) do
  local v=ns.NormalizePercent(k,ns.db[k])
  if not v or v~=v then v=ns.defaults[k] end
  ns.db[k]=math.max(r[1],math.min(r[2],v))
 end
 for _,k in ipairs({"maxDungeonsInTop3","rxpLookahead","rxpLookbehind","rxpRawScanLimit","maxItemRequests","dungeonBelow","dungeonAbove","rxpNearSteps","onRouteSteps","questLogWarn"}) do ns.db[k]=math.floor(ns.db[k]) end
 -- 0.6.0 removed NSA's own stat weights; a stale custom table is ignored and dropped.
 ns.db.customWeights=nil
 local s=ns.db.overlay
 local limits={scale={0.6,2},opacity={0.15,1},width={240,480},height={110,360},x={-10000,10000},y={-10000,10000}}
 for key,bounds in pairs(limits) do
  local v=tonumber(s[key]); if not v or v~=v or v==math.huge or v==-math.huge then v=ns.defaults.overlay[key] end
  s[key]=math.max(bounds[1],math.min(bounds[2],v))
 end
 local anchors={CENTER=true,TOP=true,BOTTOM=true,LEFT=true,RIGHT=true,TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true}
 if not anchors[s.p] then s.p="CENTER" end; if not anchors[s.rp] then s.rp="CENTER" end
 -- The notice ledger contains only our canonical keys and booleans, never source payloads.
 for k,v in pairs(ns.db.dungeonNotified) do
  if type(k)~="string" or not k:match("^%d+:[%w_%-]+$") or v~=true then ns.db.dungeonNotified[k]=nil end
 end
 -- 0.6.2 abandon log: our own records only (questID, strings, time), capped.
 local kept={}
 for _,e in ipairs(ns.db.abandonLog) do
  if type(e)=="table" and tonumber(e.questId) then
   local function s(v) return type(v)=="string" and v or nil end
   kept[#kept+1]={questId=tonumber(e.questId),title=s(e.title) or "",time=tonumber(e.time),tier=s(e.tier),reason=s(e.reason),npc=s(e.npc),hint=s(e.hint)}
  end
 end
 while #kept>50 do table.remove(kept,1) end
 ns.db.abandonLog=kept
 ns.db.minimap.angle=tonumber(ns.db.minimap.angle) or 220
 local tabs={advice=true,quests=true,dungeons=true,routes=true,abandon=true,settings=true,help=true}
 if not tabs[ns.db.lastTab] then ns.db.lastTab="advice" end
 ns.db.schemaVersion=2; ns.db.version=ns.VERSION
end
-- 0.6.1 realtime refresh. Kai: follow accept/turn-in and RXP step changes like RXP
-- does, in combat too. Only our own ordinary frames are touched (SetText/Show/Hide/
-- SetPoint); no protected/secure API is ever called. Bag/supply scans, Questie aura
-- invalidation and the on-demand GI Plan load wait for PLAYER_REGEN_ENABLED.
ns.REFRESH_DELAY=0.25 -- trailing debounce: Flush runs this long after the LAST event
ns.refresh={gen=0,pending=false,due=nil,timerless=false,flushes=0,combatFlushes=0,deferredSupplies=false}
local R=ns.refresh
function ns.Active()
 return ns.UI:IsShown() or ns.Overlay:IsShown() or
  -- hideInCombat only hides the overlay; keep computing so it is fresh when shown again.
  (ns.Overlay.frame~=nil and ns.Overlay:Wanted() and true) or
  (ns.db and ns.db.arrow and ns.Arrow.frame and ns.Arrow.frame:IsShown()) or false
end
function ns.Flush()
 if not ns.db then return false end
 -- A direct flush supersedes any trailing timer still in flight.
 R.gen=R.gen+1; R.pending=false; R.due=nil
 ns.DungeonPrompt:Check() -- waits for out-of-combat by itself
 if not ns.Active() or not next(ns.dirty) then return false end
 local combat=C.Combat()
 local dirty=ns.dirty; ns.dirty={}
 if combat then
  -- Keep it light in combat: the bag scan is deferred to PLAYER_REGEN_ENABLED.
  if dirty.supplies or dirty.all or dirty.gear then R.deferredSupplies=true end
  dirty.supplies=nil
  if not next(dirty) then return false end
 else
  ns.AdapterGI:MaybeLoad()
 end
 -- A step change must never reuse the previous step's RXP snapshot.
 if dirty.all or dirty.rxp then ns.AdapterRXP:Invalidate() end
 local start=debugprofilestop and debugprofilestop()
 -- Incremental: geo -> distances/flags/re-slice only; supplies -> bag scan only;
 -- xp -> XP line only; anything else -> full rebuild (quest log + RXP + re-rank).
 local ok,result,mode=pcall(ns.Advisor.Update,ns.Advisor,dirty)
 if not ok then
  for k,v in pairs(dirty) do ns.dirty[k]=v end
  ns.lastError=tostring(result); ns.Print("刷新失败，可用 /nsa src 查看来源。")
 else
  ns.lastError=nil; ns.lastFlushMode=mode
 end
 if start then ns.lastBuildMS=debugprofilestop()-start end
 R.flushes=R.flushes+1; if combat then R.combatFlushes=R.combatFlushes+1 end
 if ok then
  if not combat and (dirty.all or dirty.supplies or dirty.gear) then ns.Supplies:Refresh(); R.deferredSupplies=false end
  -- Overlay and arrow always move together with the ranking, in combat too.
  ns.Overlay:Update(ns.Advisor.result); ns.Arrow:Sync(ns.Advisor.result)
 end
 ns.UI:Refresh()
 return ok
end
-- Trailing debounce: every call restarts the delay, so QUEST_TURNED_IN followed a
-- moment later by QUEST_LOG_UPDATE produces one Flush after the last event. Older
-- timers see a newer generation and do nothing. Hidden surfaces keep their dirty
-- flags; opening the panel/overlay forces all + Flush.
function ns.QueueRefresh()
 if not ns.db then return false end
 if not ns.Active() and not ns.DungeonPrompt.pendingLevel then return false end
 R.gen=R.gen+1; local gen=R.gen
 local delay=tonumber(ns.REFRESH_DELAY) or 0.25
 R.pending=true; R.due=C.Now()+delay
 -- Without C_Timer we never flush synchronously: the event-frame OnUpdate fires it.
 R.timerless=not C.After(delay,function()
  if gen~=R.gen then return end -- superseded by a later event or a direct Flush
  R.pending=false; R.due=nil
  ns.Flush()
 end)
 return true
end
function ns.MarkDirty(kind)
 if kind=="all" then ns.dirty.all=true
 elseif kind then ns.dirty[kind]=true end
 ns.QueueRefresh()
end
-- RXP step hooks: observation only (mark dirty + queue). Never assign into RXP
-- tables, never SendMessage/SendEvent/HookMessage, never write RXPCData/settings.
-- Targets: RXPGuides\GuideWindow.lua:755 addon.SetStep; RXPGuides.lua:86
-- addon.RegisterMessage; messages sent at GuideWindow.lua:732/800/906.
local RXP_MESSAGES={"RXP_STEP_ACTIVATED","RXP_STEP_COMPLETE","RXP_STEP_DEACTIVATED"}
ns.rxpHooks={setStep=false,messages=false,registered={},events=0}
local H=ns.rxpHooks
local function onRXPStep()
 -- pcall: an error here must never propagate back into RXP's own call chain.
 pcall(function() H.events=H.events+1; ns.MarkDirty("rxp") end)
end
H.callback=onRXPStep
function ns.HookRXP()
 local rxp=RXP
 if type(rxp)~="table" then return false end
 if H.target~=rxp then H.target=rxp; H.setStep=false; H.messages=false; H.registered={} end
 if not H.setStep and type(rxp.SetStep)=="function" and type(hooksecurefunc)=="function" then
  H.setStep=pcall(hooksecurefunc,rxp,"SetStep",onRXPStep)==true
 end
 if not H.messages and type(rxp.RegisterMessage)=="function" then
  local all=true
  for _,m in ipairs(RXP_MESSAGES) do
   if not H.registered[m] then
    H.registered[m]=pcall(rxp.RegisterMessage,rxp,m,onRXPStep)==true
    all=all and H.registered[m]
   end
  end
  H.messages=all
 end
 return H.setStep or H.messages
end
function ns.HookStatus()
 local function part(ok,name) return name..(ok and " 已挂接" or " 未挂接") end
 return part(H.setStep,"SetStep").."；"..part(H.messages,"步骤消息")..
  ((H.setStep and H.messages) and "" or "（未挂接部分由 2 秒轮询兜底）").."；触发 "..H.events.." 次"
end
-- UNIT_AURA only matters for Questie's XP-buff multiplier: throttle and only drop the XP cache.
local AURA_THROTTLE=15
local lastAura,auraPending
function ns.AuraChanged()
 -- Deferred in combat; PLAYER_REGEN_ENABLED replays it.
 if C.Combat() then auraPending=true; return false end
 local now=C.Now()
 if lastAura and now-lastAura<AURA_THROTTLE then auraPending=true; return false end
 lastAura=now; auraPending=false
 ns.AdapterQuestie:InvalidateXP(); ns.MarkDirty("aura")
 return true
end
local f=CreateFrame("Frame"); ns.eventFrame=f
local relevant={Questie=true,RXPGuides=true,GearInsight_Forever=true,GearInsight_Forever_Plan=true,DungeonsForever=true,ForeverDungeonRoutes=true,XR_DungeonGuide=true,Pawn=true}
local function handle(_,event,a,b)
 if event=="ADDON_LOADED" then
  if a==addonName then
   parent.db.leveling=parent.db.leveling or {}
   ns.db=parent.db.leveling; ns.ValidateSettings()
   -- 0.6.16: Kai turned the arrow and the floating window off; once only, /nsa arrow or /nsa overlay brings them back.
   if not ns.db.mig0616 then ns.db.arrow=false; ns.db.overlay.show=false; ns.db.mig0616=true end
   ns.AdapterQuestie:WatchReady()
   parent.levelModule=ns
   handle(f,"PLAYER_LOGIN")
  elseif relevant[a] then
   for _,adapter in ipairs(ns.adapters) do adapter:Invalidate() end
   if a=="RXPGuides" then ns.HookRXP() end
   ns.Gear:Invalidate(); ns.AdapterQuestie:WatchReady(); ns.DungeonKeys:Audit(); ns.DungeonPrompt:Queue(); ns.MarkDirty("all")
  end
 elseif event=="PLAYER_LOGIN" then
  if ns.started or not ns.db then return end
  ns.started=true
  local _,class=UnitClass("player"); ns.isHunter=class=="HUNTER"
  ns.Minimap:Init(); ns.Overlay:Init(); ns.Arrow:Init(); ns.HookRXP()
  -- PLAYER_ENTERING_WORLD follows immediately and also marks all; one debounced Flush.
  ns.AdapterQuestie:WatchReady(); ns.DungeonKeys:Audit(); ns.dirty.all=true
  ns.DungeonPrompt:Queue(); ns.QueueRefresh()
 elseif event=="GET_ITEM_INFO_RECEIVED" or event=="ITEM_DATA_LOAD_RESULT" then
  C.ItemReceived(a,b,event)
 elseif event=="PLAYER_REGEN_ENABLED" then
  -- Visibility first, then an immediate Flush (overlay + arrow + panel together).
  -- Replays the work deferred in combat: aura XP cache, bag scan, item requests.
  ns.Overlay:Visibility()
  if auraPending then ns.AuraChanged() end
  ns.dirty.quests=true; ns.dirty.supplies=true
  ns.Flush()
 elseif event=="PLAYER_REGEN_DISABLED" then
  -- Visibility only (hideInCombat); the in-combat compute path stays on.
  ns.Overlay:Visibility()
 elseif event=="PLAYER_ENTERING_WORLD" then
  -- After a loading screen the log, RXP step and position may all have changed.
  ns.HookRXP(); ns.MarkDirty("all")
 elseif event=="PLAYER_XP_UPDATE" then
  -- Light path: XP line / overlay only (turn-ins also fire quest events -> full rebuild).
  if a==nil or a=="player" then ns.MarkDirty("xp") end
 elseif event=="UNIT_QUEST_LOG_CHANGED" then
  -- Same gate as RXP functions.lua:1836: only the player's own log.
  if a=="player" then ns.MarkDirty("quests") end
 elseif event=="PLAYER_EQUIPMENT_CHANGED" then
  ns.Gear:Invalidate(); ns.MarkDirty("gear")
 elseif event=="PLAYER_LEVEL_UP" then
  -- 0.6.3: full rebuild so 等级不足·N级可接 step hints clear the moment he dings.
  ns.DungeonPrompt:Queue(a); ns.Gear:Invalidate(); ns.AdapterQuestie:Invalidate(); ns.MarkDirty("all")
 elseif event=="BAG_UPDATE_DELAYED" or event=="UNIT_INVENTORY_CHANGED" or event=="PET_DIET_CHANGED" or event=="UNIT_PET" then
  if event~="UNIT_INVENTORY_CHANGED" and event~="UNIT_PET" or a=="player" then ns.MarkDirty("supplies") end
 elseif event=="UNIT_AURA" then
  if a=="player" then ns.AuraChanged() end
 elseif event=="ZONE_CHANGED_NEW_AREA" or event=="ZONE_CHANGED" then
  ns.MarkDirty("geo")
 else
  -- QUEST_LOG_UPDATE / QUEST_ACCEPTED / QUEST_REMOVED / QUEST_TURNED_IN / QUEST_WATCH_UPDATE
  ns.MarkDirty("quests")
 end
end
f:SetScript("OnEvent",handle)
-- UNIT_QUEST_LOG_CHANGED only when the client says it exists (RXP functions.lua:107-124).
function ns.EventList()
 local list={"ADDON_LOADED","PLAYER_LOGIN","PLAYER_ENTERING_WORLD","QUEST_LOG_UPDATE","QUEST_ACCEPTED",
  "QUEST_REMOVED","QUEST_TURNED_IN","QUEST_WATCH_UPDATE","PLAYER_XP_UPDATE","PLAYER_EQUIPMENT_CHANGED","PLAYER_LEVEL_UP","GET_ITEM_INFO_RECEIVED",
  "BAG_UPDATE_DELAYED","UNIT_INVENTORY_CHANGED","PET_DIET_CHANGED","UNIT_PET",
  "ITEM_DATA_LOAD_RESULT","ZONE_CHANGED_NEW_AREA","ZONE_CHANGED","UNIT_AURA","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED"}
 local eu=C_EventUtils
 if type(eu)=="table" and type(eu.IsEventValid)=="function" and C.Call(eu.IsEventValid,"UNIT_QUEST_LOG_CHANGED")==true then
  list[#list+1]="UNIT_QUEST_LOG_CHANGED"
 end
 return list
end
function ns.RegisterEvents(frame)
 local done={}
 for _,event in ipairs(ns.EventList()) do
  if pcall(frame.RegisterEvent,frame,event) then done[#done+1]=event end
 end
 return done
end
ns.registeredEvents=ns.RegisterEvents(f)
local elapsed=0; local rev
-- Runs in combat too: debounce rescue every frame, 2s RXP revision poll (kept as a
-- fallback even with hooks), aura replay out of combat, and geo movement.
f:SetScript("OnUpdate",function(_,dt)
 if not ns.db then return end
 if R.pending and R.due and C.Now()>=R.due+(R.timerless and 0 or 1) then ns.Flush() end
 elapsed=elapsed+(tonumber(dt) or 0); if elapsed<2 then return end; elapsed=0
 if not (H.setStep and H.messages) then ns.HookRXP() end
 if not ns.Active() then return end
 local nextRev=ns.AdapterRXP:Revision()
 if rev~=nextRev then rev=nextRev; ns.MarkDirty("rxp") end
 if auraPending and not C.Combat() and (not lastAura or C.Now()-lastAura>=AURA_THROTTLE) then ns.AuraChanged() end
 local old=ns.Geo.player; local pos=ns.Geo:Player()
 if pos and (not old or pos.instance~=old.instance or (pos.x-old.x)^2+(pos.y-old.y)^2>100) then ns.MarkDirty("geo") end
 -- Rescue: anything still dirty without a pending timer (e.g. a skipped delayed Flush).
 if next(ns.dirty) and not R.pending and not ns.lastError then ns.QueueRefresh() end
 ns.AdapterQuestie:WatchReady()
end)
function ns.Command(msg)
 local command,key,value=(msg or ""):match("^%s*(%S*)%s*(%S*)%s*(.-)%s*$")
 command=command:lower()
 if command=="fb" or command=="dungeon" then ns.DungeonPlan:Command(key,value)
 elseif command=="cd" or command=="cooldown" then
  ns.Cooldowns:PrintAll()
 elseif command=="src" or command=="sources" then ns.Advisor:PrintSources()
 elseif command=="stats" then
  local s=ns.Telemetry:Summary()
  ns.Print("自动记录：",s and s.state or "等待角色","；在线秒数：",s and s.onlineSeconds or 0,
   "；已观测总经验：",s and s.xpObserved or 0,"；任务交付：",s and s.questXPObserved or 0,
   "；死亡：",s and s.deaths or 0,"；reload/退出后写入磁盘。")
 elseif command=="review" then
  ns.Export:PrepareReview(); ns.db.sections.ai_review=true; ns.UI:Open(); ns.UI:SetTab('advice')
 elseif command=="snapshot" then
  local ok=ns.Snapshot:Capture("slash")
  ns.Print(ok and "角色快照已更新；/reload 或下线后写入本插件存档。经验估算与实际交付分开记录。" or "快照未更新。")
 elseif command=="export" then ns.Snapshot:Capture("export"); ns.Export:Save()
 elseif command=="refresh" then ns.MarkDirty("all"); ns.Flush()
 elseif command=="abandon" then
  -- Opens the checklist only (all unchecked). Nothing is abandoned here.
  ns.UI:OpenAbandon()
 elseif command=="rxpskip" then
  -- 0.6.3: user-typed only. Advances RXP via its public SetStep (pcall) or just hints.
  ns.RXPCheck:Advance("slash")
 elseif command=="set" then
  value=(value or ""):gsub("%%$","")
  if ranges[key] and tonumber(value) then ns.db[key]=ns.NormalizePercent(key,value)
  elseif type(ns.defaults[key])=="boolean" and (value=="true" or value=="false") then ns.db[key]=value=="true"
  else ns.Print("用法：/nsa set 设置名 数值或 true/false（groupPenalty 20 = 20%）"); return end
  ns.ValidateSettings(); ns.MarkDirty("all")
  ns.UI:Refresh(); ns.Print(key,"=",ns.db[key])
 elseif command=="settings" then
  for k,v in pairs(ns.db) do if type(v)=="number" or type(v)=="boolean" then ns.Print(k,"=",v) end end
 elseif command=="overlay" then
  if key=="" then ns.Overlay:Toggle()
  elseif key=="lock" then ns.Overlay:Set("locked",true)
  elseif key=="unlock" then ns.Overlay:Set("locked",false)
  elseif (key=="scale" or key=="opacity" or key=="width" or key=="height") and tonumber(value) then ns.Overlay:Set(key,tonumber(value))
  elseif (key=="hideInCombat" or key=="show") and (value=="true" or value=="false") then ns.Overlay:Set(key,value=="true")
  else ns.Print("/nsa overlay [lock|unlock|scale N|opacity N|width N|height N|hideInCombat true/false|show true/false]") end
 elseif command=="arrow" and key=="clear" or command=="clear" then ns.Arrow:ClearRoute(); ns.Print("已清除路线箭头。")
 elseif command=="arrow" then ns.Arrow:Toggle()
 elseif command=="minimap" then ns.db.minimap.hide=not ns.db.minimap.hide; ns.Minimap:Update()
 elseif command=="debug" then ns.db.debug=not ns.db.debug; ns.UI:Refresh()
 elseif command=="perf" then
  local n=ns.Advisor.counts
  ns.Print("最近刷新 ms：",ns.lastBuildMS or "unknown","；方式：",ns.lastFlushMode or "-","；整套重建：",n.rebuild,"；仅位置：",n.regeo,
   "；RXP 扫描：",ns.AdapterRXP.scanCount or 0,"；副本静态构建：",ns.Dungeons.buildCount,
   "；刷新：",R.flushes,"（战斗中 ",R.combatFlushes,"）；RXP 钩子触发：",H.events)
 elseif command=="help" then
  ns.Print("/nsa /nextstep；src；settings；set 名称 值；refresh；abandon；rxpskip；stats；review；snapshot；export；minimap；overlay；arrow；arrow clear / clear；perf；debug")
  ns.Print("/nsa abandon：打开放弃勾选列表（可放弃 / 看进度 / 保留），默认全不勾；仅为建议，确认前不会放弃任何任务，战斗中不可用。")
  ns.Print("/nsa rxpskip：当前 RXP 步可跳过时，让 RXP 跳到下一可做步（RXP 窗口里的步号）；只在你输入时执行，战斗中不可用；RXP 无 SetStep 时只提示。跳步提示开关：/nsa set rxpSkipHints true/false。")
 else ns.UI:Toggle() end
end
