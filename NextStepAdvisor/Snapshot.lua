-- 0.6.4: bounded, read-only player-state capture into NSA's own SavedVariables.
-- No foreign database payloads, chat, guild/party identities or guide bodies.
local _,ns=...
local C=ns.Compat
local S={pending=false,elapsed=0}; ns.Snapshot=S
local function num(v) local n=tonumber(v); if n and n==n and n~=math.huge and n~=-math.huge then return n end end
local function boolean(v) if type(v)=="boolean" then return v end end
local function stamp() return num(C.Call(GetServerTime)) or num(C.Call(time)) end
local function append(t,v,cap) t[#t+1]=v; while #t>cap do table.remove(t,1) end end
-- Review metadata is a data-quality checklist, NOT a model-generated route.
function S:ReviewSummary(data)
 local out={kind='external_ai_input',status='awaiting_external_review',questCount=0,
  readyCount=0,unknownObjectiveCount=0,failedCount=0,routeCount=0,
  caution='rule summary only; no AI called; disk freshness is verified by the desktop reader'}
 for _,q in ipairs(data.quests or {}) do
  out.questCount=out.questCount+1
  if q.complete==true then out.readyCount=out.readyCount+1 end
  if q.failed==true then out.failedCount=out.failedCount+1 end
  if not q.objectivesKnown then out.unknownObjectiveCount=out.unknownObjectiveCount+1 end
 end
 for _,e in ipairs((data.routeContext or {}).quests or {}) do
  if e.shown==true and e.timingKnown==true and not e.past and not e.skipped then out.routeCount=out.routeCount+1 end
 end
 out.xpKnown=data.player and type(data.player.xp)=='number' and type(data.player.xpMax)=='number' and data.player.xpMax>0 or false
 return out
end
function S:Objectives(q)
 local out={}
 local list=C.Call(C_QuestLog and C_QuestLog.GetQuestObjectives,q.id)
 if type(list)=="table" and #list>0 then
  for i,o in ipairs(list) do
   if i>32 then break end
   if type(o)=="table" then out[#out+1]={text=type(o.text)=="string" and o.text or nil,
    type=type(o.type)=="string" and o.type or nil,have=num(o.numFulfilled),need=num(o.numRequired),
    finished=boolean(o.finished)} end
  end
  return out,"C_QuestLog.GetQuestObjectives"
 end
 local n=num(C.Call(GetNumQuestLeaderBoards,q.logIndex))
 if n and n>0 then
  for i=1,math.min(32,n) do
   local text,kind,done=C.Call(GetQuestLogLeaderBoard,i,q.logIndex)
   local a,b=tostring(text or ""):match("(%d+)%s*/%s*(%d+)")
   out[#out+1]={text=text,type=kind,have=num(a),need=num(b),finished=boolean(done)}
  end
  return out,"GetQuestLogLeaderBoard"
 end
 return out,"unknown"
end
function S:ReadBags()
 local out={}
 local numSlots=(C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
 local itemInfo=(C_Container and C_Container.GetContainerItemInfo) or GetContainerItemInfo
 local questInfo=(C_Container and C_Container.GetContainerItemQuestInfo) or GetContainerItemQuestInfo
 for bag=0,4 do
  local n=tonumber(C.Call(numSlots,bag)) or 0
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
    if questInfo then
     local q,qid,active=C.Call(questInfo,bag,slot)
     if type(q)=="table" then q,qid,active=q.isQuestItem,q.questID,q.isActive end
     e.isQuestItem=q and true or nil; e.startsQuest=num(qid); e.questActive=active and true or nil
    end
    out[#out+1]=e
   end
  end
 end
 return out
end
function S:Capture(reason)
 if type(ns.db)~="table" then return false end
 local log=ns.Quests:ReadLog()
 local logSource=ns.Quests.logSource
 local completed,known=ns.Quests.completed,ns.Quests.completionKnown
 local data={schemaVersion=2,addonVersion=ns.VERSION,capturedAt=stamp(),reason=reason or "manual",
  player={level=num(C.Call(UnitLevel,"player")),xp=num(C.Call(UnitXP,"player")),
   xpMax=num(C.Call(UnitXPMax,"player")),restedXP=num(C.Call(GetXPExhaustion))},
  questLogSource=logSource,quests={},completedIDs={},completionKnown=known,
  equipment={},sources={},limits={quests=100,objectivesPerQuest=32,history=12,turnins=200,encounters=100}}
 data.player.name=C.Call(UnitName,"player"); data.player.realm=C.Call(GetRealmName)
 data.player.guid=C.Call(UnitGUID,"player")
 data.player.zone=C.Call(GetZoneText); data.player.subzone=C.Call(GetSubZoneText)
 local _,class=C.Call(UnitClass,"player"); data.player.class=class
 -- At logout some clients return 0/0 XP and empty objectives after player data unloads.
 -- Keep the last valid whole snapshot, with its ORIGINAL sample time, rather than overwrite it.
 if data.player.level and data.player.level<60 and (not data.player.xpMax or data.player.xpMax<=0) then
  local previous=ns.db.analysisSnapshot
  if reason=='logout' and type(previous)=='table' and type(previous.player)=='table' and
   data.player.guid~=nil and previous.player.guid==data.player.guid and previous.player.xpMax and previous.player.xpMax>0 then
   local kept=ns.Copy(previous)
   kept.persistenceAttemptAt=data.capturedAt;kept.persistenceNote='logout APIs unavailable; retained earlier snapshot and capturedAt'
   if ns.Telemetry then kept.telemetry=ns.Telemetry:Summary() end
   ns.db.analysisSnapshot=kept;self.pending=false;self.elapsed=0
   return true,kept
  end
  data.player.xp=nil;data.player.xpMax=nil;data.player.xpUnavailable=true
 end
 local pack=ns.AdapterRXP.Pack and C.Call(ns.AdapterRXP.Pack,ns.AdapterRXP)
 local current=type(RXP)=="table" and RXP.currentGuide
 local saved=type(RXPCData)=="table" and RXPCData or {}
 data.rxp={ready=ns.AdapterRXP:IsReady(),guide=type(current)=="table" and current.name or saved.currentGuideName,
  group=type(current)=="table" and current.group or saved.currentGuideGroup,
  step=num(saved.currentStep),stepId=num(saved.currentStepId),
  packComplete=type(pack)=="table" and pack.complete==true,packTrusted=type(pack)=="table" and pack.trusted==true}
 -- Bounded derived facts for offline AI; no guide text or whole third-party tables.
 data.routeContext={scope='current RXP scan window only',quests={},limit=60}
 data.routeContext.groupIntent=ns.db.groupIntent~=false
 data.routeContext.conditionsCaution='runtime scan only; hidden/skipped/past rows are not next actions; future acceptance does not prove current eligibility'
 local scan=ns.Compat.Call(ns.AdapterRXP.Scan,ns.AdapterRXP)
 if type(scan)=='table' then
  local used={}
  for _,e in ipairs(scan) do
   if #data.routeContext.quests>=60 then data.routeContext.truncated=true;break end
   local id=tonumber(e.questId)
   local key=tostring(id)..':'..tostring(e.tag)..':'..tostring(e.index)
   if id and not used[key] then
    used[key]=true
    local b=ns.Quests:AcceptBlock(id)
    local meta=ns.AdapterQuestie:GetQuest(id)
    local missing=meta and ns.Quests:MissingPrereqs(meta) or {}
    local active=ns.Quests:InLog(id)
    local row={id=id,title=meta and meta.name,tag=e.tag,shown=e.shown,rawStep=e.index,stepId=e.stepId,past=e.past,timingKnown=e.timingKnown,skipped=e.skipped,
     inLog=ns.Quests:InLog(id)~=nil,completed=ns.Quests:IsDone(id),block=b and {kind=b.kind,detail=b.detail,prereq=b.prereq,root=b.root},missingPrerequisites={}}
    row.state=active and (active.failed and 'failed' or active.statusUnknown and 'status_unknown' or active.complete and 'ready_to_turnin' or 'in_progress') or
     (row.completed==true and 'turned_in' or row.completed==nil and 'history_unknown' or 'not_accepted')
    for i,x in ipairs(missing) do if i<=10 then row.missingPrerequisites[#row.missingPrerequisites+1]={id=x.id,active=x.active,anyOf=x.anyOf} end end
    data.routeContext.quests[#data.routeContext.quests+1]=row
   end
  end
 else data.routeContext.unknown=true end
 local byC={}
 for _,c in ipairs((ns.Advisor.result and ns.Advisor.result.candidates) or {}) do
  if c.kind=="quest" then byC[c.questId]=c end
 end
 local advice={}
 for i,q in ipairs(log) do
  if i>100 then break end
  local objects,source=self:Objectives(q)
  local row={id=q.id,title=q.title,level=q.level,complete=q.complete,failed=q.failed,
   statusUnknown=q.statusUnknown or nil,objectives=objects,objectiveSource=source,
   objectivesKnown=#objects>0,objectiveCaution=#objects==0 and "empty result is not zero progress or proof of no objectives" or nil}
  -- Refresh XP independently of the UI's possibly stale rank result; source-labelled estimate.
  local native=C.QuestLogXP and C.QuestLogXP(q.id,q.logIndex)
  if native then row.estimatedXP=native; row.xpSource="game quest log reward XP"
  else
   row.estimatedXP=ns.AdapterQuestie:GetXP(q.id)
   row.xpSource=row.estimatedXP and "Questie estimate x questieXPScale; not observed turn-in XP" or "unknown"
  end
  if type(pack)=="table" then
   row.rxpFutureUse=pack.laterUse[q.id]~=nil
   row.rxpFutureKnown=pack.complete==true and pack.trusted==true
   row.rxpOptionalAbandon=pack.optAbandon[q.id]==true
  end
  local c=byC[q.id]
  if ns.Abandon and not C.Combat() then
   local fresh={xp=row.estimatedXP,xpSource=row.xpSource,flags={}}
   local _,gray=ns.Quests:Decay(q.level); fresh.flags.gray=gray
   fresh.groupRequired=c and c.groupRequired
   local ok,e=pcall(ns.Abandon.Evaluate,ns.Abandon,q,fresh,pack,ns.db.groupIntent~=false,data.player.xpMax)
   if ok and e then advice[#advice+1]=e; row.cleanup={tier=e.tier,score=e.score,reason=e.reason,midChain=e.midChain}
   elseif not ok then self.lastCleanupError=tostring(e); row.cleanupUnknown=true end
  end
  data.quests[#data.quests+1]=row
 end
 if ns.TaskLedger then
  -- Use this fresh log and fresh advice, never the UI's previous classifications.
  local ok,board=pcall(ns.TaskLedger.Build,ns.TaskLedger,log,advice,nil)
  if ok then data.taskLedger=ns.TaskLedger:Snapshot(board) else data.taskLedgerUnknown=true end
 end
 for id,yes in pairs(completed) do if yes and type(id)=="number" then data.completedIDs[#data.completedIDs+1]=id end end
 table.sort(data.completedIDs)
 for slot=1,19 do
  local id=num(C.Call(GetInventoryItemID,"player",slot))
  if id then data.equipment[#data.equipment+1]={slot=slot,id=id,link=C.Call(GetInventoryItemLink,"player",slot)} end
 end
 if ns.Cooldowns then local okc,cds=pcall(ns.Cooldowns.Summary,ns.Cooldowns); if okc then data.cooldowns=cds end end
 -- 0.6.11: read-only bag contents (bags 0-4) for offline review of quest items. Local SV only.
 local okBags,bags=pcall(self.ReadBags,self)
 if okBags and type(bags)=="table" then
  local previous=ns.db.analysisSnapshot
  if #bags==0 and reason=="logout" and type(previous)=="table" and type(previous.bags)=="table" and #previous.bags>0 then
   data.bags=previous.bags; data.bagsKeptFrom=previous.capturedAt
  else data.bags=bags end
 else data.bagsUnknown=true end
 for _,name in ipairs({"Questie","BtWQuests","RXPGuides","Pawn","DBM-Core","ForeverDungeonRoutes","GearInsight_Forever"}) do
  data.sources[#data.sources+1]={name=name,loaded=C.Loaded(name),version=C.Version(name)}
 end
 local name,kind,_,_,_,_,_,instanceID=C.Call(GetInstanceInfo)
 data.instance={name=name,type=kind,id=num(instanceID),evidence="current instance only; not completion"}
 if ns.Telemetry then ns.Telemetry:ObserveQuests(log); data.telemetry=ns.Telemetry:Summary() end
 if ns.TelemetrySources then
  local ok,observations=pcall(ns.TelemetrySources.Read,ns.TelemetrySources)
  if ok then data.integrations=observations else self.lastSourceError=tostring(observations); data.integrationsUnknown=true end
 end
 ns.db.analysisSequence=(tonumber(ns.db.analysisSequence) or 0)+1
 data.sequence=ns.db.analysisSequence
 data.review=self:ReviewSummary(data)
 ns.db.analysisSnapshot=data
 ns.db.analysisHistory=type(ns.db.analysisHistory)=="table" and ns.db.analysisHistory or {}
 append(ns.db.analysisHistory,{at=data.capturedAt,level=data.player.level,xp=data.player.xp,xpMax=data.player.xpMax,
  questCount=#data.quests,reason=data.reason},12)
 self.pending=false; self.elapsed=0
 return true,data
end
function S:OnEvent(event,a,b,c,d,e)
 if not ns.db then return end
 if event=="PLAYER_LOGOUT" then self:Capture("logout"); return end
 if event=="QUEST_TURNED_IN" then
  ns.db.observedTurnins=type(ns.db.observedTurnins)=="table" and ns.db.observedTurnins or {}
  append(ns.db.observedTurnins,{at=stamp(),id=num(a),xp=num(b),money=num(c),
   level=num(C.Call(UnitLevel,"player")),source="QUEST_TURNED_IN"},200)
 elseif event=="ENCOUNTER_END" then
  ns.db.observedEncounters=type(ns.db.observedEncounters)=="table" and ns.db.observedEncounters or {}
  local _,_,_,_,_,_,_,instanceID=C.Call(GetInstanceInfo)
  append(ns.db.observedEncounters,{at=stamp(),encounterID=num(a),name=type(b)=="string" and b or nil,
   difficulty=num(c),groupSize=num(d),success=e==1,instanceID=num(instanceID),
   source="ENCOUNTER_END; not full-dungeon or quest completion"},100)
 end
 self.pending=true -- coalesced; independent of whether the UI is visible
end
local frame=CreateFrame("Frame"); S.frame=frame
for _,event in ipairs({"PLAYER_ENTERING_WORLD","PLAYER_LOGOUT","QUEST_LOG_UPDATE","QUEST_TURNED_IN",
 "PLAYER_XP_UPDATE","PLAYER_LEVEL_UP","PLAYER_EQUIPMENT_CHANGED","ZONE_CHANGED_NEW_AREA","ENCOUNTER_END"}) do
 pcall(frame.RegisterEvent,frame,event)
end
frame:SetScript("OnEvent",function(_,...) S:OnEvent(...) end)
frame:SetScript("OnUpdate",function(_,dt)
 if not S.pending or not ns.db then return end
 S.elapsed=S.elapsed+(tonumber(dt) or 0)
 if S.elapsed>=10 and not C.Combat() then
  local ok,err=pcall(S.Capture,S,"events")
  if not ok then S.lastError=tostring(err); S.pending=false; S.elapsed=0 end
 end
end)
