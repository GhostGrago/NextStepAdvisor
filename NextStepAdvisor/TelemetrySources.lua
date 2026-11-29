-- Current-player observations only. Never import source databases or mutate a provider.
local _,ns=...
local C=ns.Compat
local P={}; ns.TelemetrySources=P
local function number(v) local n=tonumber(v); if n and n==n and n>=0 and n<math.huge then return n end end
local function at(t,...)
 for i=1,select('#',...) do if type(t)~='table' then return nil end; t=rawget(t,select(i,...)) end
 return t
end
local function fields(t,keys)
 local out={}
 for _,k in ipairs(keys) do local v=number(at(t,k)); if v then out[k]=v end end
 return out
end
function P:Read()
 local out={observedAt=C.Call(GetServerTime) or C.Call(time),selection='current player only; no fuzzy identity match'}
 local name,realm=C.Call(UnitFullName,'player')
 name=name or C.Call(UnitName,'player'); realm=(realm and realm~='') and realm or C.Call(GetRealmName)
 local key=name and realm and (name..' - '..realm)
 local session=key and at(RurutiaSuiteDB,'namespaces','ExperienceBar','char',key,'session')
 out.rurutia={ready=type(session)=='table',identity=key and 'exact name-realm' or 'unknown'}
 if type(session)=='table' then
  out.rurutia.values=fields(session,{'lastXP','lastXPMax','gainedXP','startTime','totalPlayed','levelPlayed','playedAt'})
  out.rurutia.freshness='provider cache; collectedAt is not the time each value changed'
 end
 local guid=C.Call(UnitGUID,'player')
 local profiles=at(RXPCTrackingData,'profiles')
 local found,count=nil,0
 if guid and type(profiles)=='table' then
  for _,p in pairs(profiles) do
   if at(p,'trackedGuid')==guid then found=p; count=count+1 end
  end
 end
 out.rxp={ready=count==1,identity=count==1 and 'exact GUID' or 'missing/ambiguous GUID',
  mobBucketOmitted=true,reason='localized XP messages may duplicate quest rewards; do not import mob totals'}
 if count==1 then
  local level=tonumber(C.Call(UnitLevel,'player')) or 0
  out.rxp.levels={}
  for lv=math.max(1,level-1),level do
   local row=at(found,'levels',lv)
   if type(row)=='table' then
    local r={level=lv,quests={},questXP=0,deaths=number(at(row,'deaths')),coverage='up to 100 quest records per level'}
    local quests=at(row,'quests'); local seen={}
    if type(quests)=='table' then
     for _,zone in pairs(quests) do
      if type(zone)=='table' then
       for id,xp in pairs(zone) do
        local q=number(id); xp=number(xp)
        if q and xp and not seen[q] and #r.quests<100 then
         seen[q]=true; r.quests[#r.quests+1]={id=q,xp=xp}; r.questXP=r.questXP+xp
        end
       end
      end
     end
    end
    table.sort(r.quests,function(a,b) return a.id<b.id end)
    out.rxp.levels[#out.rxp.levels+1]=r
   end
  end
 end
 out.routes={ready=type(ForeverDungeonRoutesCharDB)=='table',entries={},scope='current-character SavedVariables'}
 local progress=at(ForeverDungeonRoutesCharDB,'progress')
 if type(progress)=='table' then
  for k,v in pairs(progress) do
   if type(k)=='string' and type(v)=='table' and #out.routes.entries<80 then
    local e={key=k,started=number(at(v,'started')),finished=number(at(v,'finished')),bossMarks=0,
     evidence='route state, not all quests or bosses completed'}
    for _,stamp in pairs(at(v,'killed') or {}) do if number(stamp) then e.bossMarks=e.bossMarks+1 end end
    out.routes.entries[#out.routes.entries+1]=e
   end
  end
 end
 out.dbm={ready=false,entries={},scope='current-character saved statistics; not full-dungeon completion'}
 for _,root in ipairs({DBMPartyVanilla_SavedStats or false,DBMPartyForever_SavedStats or false}) do
  if type(root)=='table' then
   out.dbm.ready=true
   for k,v in pairs(root) do
    local kills=number(at(v,'normalKills'))
    if kills and kills>0 and #out.dbm.entries<160 and (type(k)=='string' or type(k)=='number') then
     local e=fields(v,{'normalKills','normalPulls','normalBestTime','normalLastTime'}); e.key=k
     out.dbm.entries[#out.dbm.entries+1]=e
    end
   end
  end
 end
 return out
end
