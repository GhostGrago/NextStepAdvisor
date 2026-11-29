-- Automatic, bounded player telemetry. No manual timer, chat parsing, reload or gameplay actions.
local _,ns=...
local C=ns.Compat
local T={clock=0,poll=0,stopped=false}; ns.Telemetry=T
local function number(v) local n=tonumber(v); if n and n==n and n>=0 and n<math.huge then return n end end
local function stamp() return number(C.Call(GetServerTime)) or number(C.Call(time)) end
local function push(t,v,cap) t[#t+1]=v; while #t>cap do table.remove(t,1) end end
local function xpState()
 local lv,xp,m=number(C.Call(UnitLevel,'player')),number(C.Call(UnitXP,'player')),number(C.Call(UnitXPMax,'player'))
 if lv and lv>0 and xp and m and (m>0 or lv>=60) and (m==0 or xp<=m) then return {level=lv,xp=xp,max=m} end
end
function T:Store()
 if not ns.db then return nil end
 if type(ns.db.telemetry)~='table' or ns.db.telemetry.schemaVersion~=1 then
  ns.db.telemetry={schemaVersion=1,sequence=0,sessions={},segments={},runs={},levels={},questEvents={}}
 end
 local d=ns.db.telemetry
 for _,key in ipairs({'sessions','segments','runs','levels','questEvents'}) do if type(d[key])~='table' then d[key]={} end end
 return d
end
function T:RollUp(s)
 if s.rolledUp then return end
 local d=self:Store(); if type(d.totals)~='table' then d.totals={} end
 for _,key in ipairs({'onlineSeconds','xpObserved','questXPObserved','unknownXPGaps','deaths'}) do
  d.totals[key]=(number(d.totals[key]) or 0)+(number(s[key]) or 0)
 end
 s.rolledUp=true
end
function T:Context()
 local _,kind,difficulty,_,_,_,_,id=C.Call(GetInstanceInfo)
 local mode=(kind=='party' and 'dungeon') or (kind=='raid' and 'raid') or
  ((kind=='pvp' or kind=='arena') and 'pvp') or 'world'
 local grouped=C.Call(IsInGroup)==true or (number(C.Call(GetNumGroupMembers)) or 0)>1
 local zone=C.Call(GetRealZoneText) or C.Call(GetZoneText)
 return {mode=mode,instanceID=number(id),difficulty=number(difficulty),grouped=grouped,zone=zone,
  key=mode..':'..tostring(id or 0)..':'..tostring(difficulty or 0)..':'..tostring(grouped)..':'..tostring(zone or '')}
end
function T:OpenSegment(ctx)
 local d=self:Store(); local s=self.current
 local e={sessionID=s.id,startedAt=stamp(),mode=ctx.mode,instanceID=ctx.instanceID,difficulty=ctx.difficulty,
  grouped=ctx.grouped,zone=ctx.zone,seconds=0,xpObserved=0,questXPObserved=0,deaths=0,
  combatSeconds=0,movingSeconds=0,afkSeconds=0,deadSeconds=0,taxiSeconds=0}
 push(d.segments,e,300); self.segment=e; self.context=ctx
 -- Room/subzone changes do not start another run in the same instance.
 if ctx.mode=='dungeon' and (not self.run or self.run.instanceID~=ctx.instanceID) then
  local run={sessionID=s.id,startedAt=stamp(),instanceID=ctx.instanceID,difficulty=ctx.difficulty,
   seconds=0,xpObserved=0,questXPInside=0,linkedDeliveryXP=0,bossKills=0,wipes=0,deaths=0,
   completion='unknown',bossEventIDs={}}
  push(d.runs,run,60); self.run=run
 elseif ctx.mode~='dungeon' and self.run then
  self.run.endedAt=stamp(); self.run.endReason='left_instance'; self.run=nil
 end
end
function T:Start(reason)
 if not ns.db or ns.db.telemetryEnabled==false then return false end
 local guid=C.Call(UnitGUID,'player')
 if type(guid)~='string' or guid=='' or (number(C.Call(UnitLevel,'player')) or 0)<1 then
  self.waitingForPlayer=true; return false
 end
 self.waitingForPlayer=nil
 self.stopped=false; self.stopReason=nil
 if self.current then return true end
 local d=self:Store()
 if d.openSession then
  for _,old in ipairs(d.sessions) do
   if old.id==d.openSession and not old.endedAt then
    old.endedAt=old.lastAt or old.startedAt; old.endReason='previous_session_unclosed'; self:RollUp(old)
   end
  end
 end
 d.sequence=(number(d.sequence) or 0)+1
 local sample=xpState()
 local s={id=d.sequence,guid=guid,startedAt=stamp(),startReason=reason,
  start=sample,xpBaselineKnown=sample~=nil,xpSampleAt=sample and stamp() or nil,
  onlineSeconds=0,xpObserved=0,questXPObserved=0,boundaryXP=0,unknownXPGaps=0,deaths=0,
  interpretation='observed total XP includes quest XP; never add those totals together'}
 push(d.sessions,s,30); d.openSession=s.id
 self.current=s; self.previous=sample; self.pendingLevel=nil; self.questStates={}; self.questRun={}; self.questRunCount=0
 self.clock=0; self.poll=0; self:OpenSegment(self:Context())
 return true
end
function T:SampleXP(boundary)
 if not self.current then return end
 local now=xpState(); if not now then self.current.xpReadUnavailable=true; return end
 self.current.xpReadUnavailable=nil
 local prev=self.previous
 if not prev then self.previous=now; self.current.partialXPCoverage=true; self.current.xpSampleAt=stamp(); return end
 -- A level event can precede the XP bar reset. Wait for a plausible new bar.
 if self.pendingLevel and now.level<self.pendingLevel then return end
 if now.level==prev.level and now.max~=prev.max then self.pendingLevel=prev.level+1; return end
 if now.level==prev.level+1 and now.max==prev.max and now.level<60 then
  self.pendingLevel=now.level; return
 end
 if self.pendingLevel and now.level==prev.level+1 and now.xp==prev.xp and now.xp>0 then return end
 local gain
 if now.level==prev.level and now.xp>=prev.xp then gain=now.xp-prev.xp
 elseif now.level==prev.level+1 and prev.max>0 and not prev.uncertain then gain=prev.max-prev.xp+now.xp
 elseif now.level==prev.level and self.pendingLevel then return end
 self.previous=now; self.current.last=now; self.current.lastAt=stamp(); self.current.xpSampleAt=stamp()
 if gain==nil then now.uncertain=true; self.current.unknownXPGaps=self.current.unknownXPGaps+1
 else
  self.current.xpObserved=self.current.xpObserved+gain
  if boundary then self.current.boundaryXP=self.current.boundaryXP+gain
  else
   if self.segment then self.segment.xpObserved=self.segment.xpObserved+gain end
   if self.run then self.run.xpObserved=self.run.xpObserved+gain end
  end
 end
 if now.level>prev.level then
  push(self:Store().levels,{at=stamp(),from=prev.level,to=now.level,sessionID=self.current.id,
   previousMax=prev.max,observedGain=gain},100)
 end
 self.pendingLevel=nil
end
function T:SyncContext()
 if not self.current then return end
 local ctx=self:Context()
 if ctx.key~=self.context.key then
  self:SampleXP(true)
  self.segment.endedAt=stamp(); self.segment.endReason='context_changed'
  if self.run and (ctx.mode~='dungeon' or ctx.instanceID~=self.run.instanceID) then
   self.run.endedAt=stamp(); self.run.endReason='left_instance'; self.run=nil
  end
  self:OpenSegment(ctx)
 end
end
function T:Tick(dt)
 dt=number(dt); if not dt or dt<=0 then return end
 if not self.current and (not self.stopped or self.stopReason=='disabled') then self:Start('automatic') end
 if not self.current then return end
 if ns.db.telemetryEnabled==false then self:Close('disabled'); return end
 self:SyncContext()
 local s,e=self.current,self.segment
 s.onlineSeconds=s.onlineSeconds+dt; e.seconds=e.seconds+dt; s.lastAt=stamp()
 if self.run then self.run.seconds=self.run.seconds+dt end
 local states={combatSeconds=C.Combat(),movingSeconds=(number(C.Call(GetUnitSpeed,'player')) or 0)>0,
  afkSeconds=C.Call(UnitIsAFK,'player')==true,deadSeconds=C.Call(UnitIsDeadOrGhost,'player')==true,
  taxiSeconds=C.Call(UnitOnTaxi,'player')==true}
 for key,yes in pairs(states) do if yes then e[key]=e[key]+dt end end
 self.poll=self.poll+dt
 if self.poll>=5 then self.poll=0; self:SampleXP(false) end
end
function T:ObserveQuests(log)
 if not self.current then return end
 for _,q in ipairs(log or {}) do
  if q.id then
   if self.run and q.complete and self.questStates[q.id]==false and (self.questRun[q.id] or self.questRunCount<200) then
    if not self.questRun[q.id] then self.questRunCount=self.questRunCount+1 end
    self.questRun[q.id]=self.run
   end
   if not q.statusUnknown then self.questStates[q.id]=q.complete==true end
  end
 end
end
function T:OnEvent(event,a,b,c,d,e)
 if not ns.db then return end
 if event=='PLAYER_ENTERING_WORLD' then
  self:Start(b and 'reload' or 'entering_world'); self:SyncContext(); return
 elseif event=='PLAYER_LOGOUT' then self:Close('logout_or_reload'); return end
 if not self.current then return end
 if event=='PLAYER_LEVEL_UP' then self.pendingLevel=number(a); return end
 if event=='PLAYER_XP_UPDATE' then
  if not a or a=='player' then self:SyncContext(); self:SampleXP(false) end
 elseif event=='ZONE_CHANGED_NEW_AREA' or event=='ZONE_CHANGED' or event=='GROUP_ROSTER_UPDATE' then self:SyncContext()
 elseif event=='PLAYER_DEAD' then
  self.current.deaths=self.current.deaths+1; self.segment.deaths=self.segment.deaths+1
  if self.run then self.run.deaths=self.run.deaths+1 end
 elseif event=='QUEST_TURNED_IN' then
  local id,xp=number(a),number(b)
  if id and xp then
   self.current.questXPObserved=self.current.questXPObserved+xp
   self.segment.questXPObserved=self.segment.questXPObserved+xp
   if self.run then self.run.questXPInside=self.run.questXPInside+xp
   elseif self.questRun[id] then
    local run=self.questRun[id]; run.linkedDeliveryXP=run.linkedDeliveryXP+xp; run.lastDeliveryAt=stamp()
   end
   self:SampleXP(false)
  end
 elseif event=='QUEST_ACCEPTED' or event=='QUEST_REMOVED' then
  local id=number(event=='QUEST_ACCEPTED' and b or a)
  if id then push(self:Store().questEvents,{at=stamp(),id=id,event=event,sessionID=self.current.id,
   note=event=='QUEST_REMOVED' and 'removed; not proof of abandonment' or nil},300) end
 elseif event=='ENCOUNTER_END' and self.run then
  if e==1 then
   local key=tostring(a)..':'..tostring(c)
   if not self.run.bossEventIDs[key] and self.run.bossKills<100 then
    self.run.bossEventIDs[key]=true; self.run.bossKills=self.run.bossKills+1
   end
  else self.run.wipes=self.run.wipes+1 end
 end
end
function T:Close(reason)
 if self.current then
  self:SampleXP(false)
  self.current.endedAt=stamp(); self.current.endReason=reason
  self:RollUp(self.current)
  self.segment.endedAt=stamp(); self.segment.endReason=reason
  if self.run then self.run.endedAt=stamp(); self.run.endReason=reason..'_in_instance' end
  self:Store().openSession=nil
 end
 self.current=nil; self.segment=nil; self.run=nil; self.previous=nil; self.stopped=true; self.stopReason=reason
end
function T:Summary()
 local d=self:Store(); if not d then return nil end
 local s=self.current or d.sessions[#d.sessions]
 if not s then return {enabled=ns.db.telemetryEnabled~=false,state='waiting for player'} end
 local out={enabled=ns.db.telemetryEnabled~=false,sessionID=s.id,onlineSeconds=s.onlineSeconds,xpObserved=s.xpObserved,
  questXPObserved=s.questXPObserved,boundaryXP=s.boundaryXP,unknownXPGaps=s.unknownXPGaps,deaths=s.deaths,
  xpAsOf=s.xpSampleAt,xpBaselineKnown=s.xpBaselineKnown,partialXPCoverage=s.partialXPCoverage,
  xpReadUnavailable=s.xpReadUnavailable,
  mode=self.context and self.context.mode,state=self.current and 'recording in memory' or 'session ended',
  persistence='disk updates at reload/logout; not continuous file streaming',
  stateSecondsMayOverlap=true,
  attribution='world is not necessarily questing; unknown waiting/travel intent is not inferred'}
 local known=s.unknownXPGaps==0 and s.xpBaselineKnown and not s.partialXPCoverage and not s.xpReadUnavailable
 if known and s.xpObserved>=s.questXPObserved then out.otherXP=s.xpObserved-s.questXPObserved end
 if s.onlineSeconds>0 and known then
  out.xpPerOnlineHour=s.xpObserved/s.onlineSeconds*3600
 end
 return out
end
local frame=CreateFrame('Frame'); T.frame=frame
for _,event in ipairs({'PLAYER_ENTERING_WORLD','PLAYER_LOGOUT','PLAYER_XP_UPDATE','PLAYER_LEVEL_UP',
 'PLAYER_DEAD','QUEST_TURNED_IN','QUEST_ACCEPTED','QUEST_REMOVED','ENCOUNTER_END',
 'ZONE_CHANGED_NEW_AREA','ZONE_CHANGED','GROUP_ROSTER_UPDATE'}) do pcall(frame.RegisterEvent,frame,event) end
frame:SetScript('OnEvent',function(_,...) local ok,err=pcall(T.OnEvent,T,...); if not ok then T.lastError=tostring(err) end end)
frame:SetScript('OnUpdate',function(_,dt)
 if not ns.db then return end
 T.clock=T.clock+(number(dt) or 0)
 if T.clock>=1 then
  local elapsed=T.clock; T.clock=0
  local ok,err=pcall(T.Tick,T,elapsed); if not ok then T.lastError=tostring(err) end
 end
end)
