local _,ns=...
local R={}; ns.Rank=R
function R:Effective(c)
  if c.kind=="dungeon" then
    return c.effectiveBeforePenalty and c.effectiveBeforePenalty*(1-ns.db.groupPenalty) or nil
  end
  if not c.xp then return nil end
  local mul=c.stage=="turnin" and ns.db.xpTurninMul or (c.stage=="progress" and ns.db.xpInProgressMul or ns.db.xpNotAcceptedMul)
  -- Ready elite quests no longer require a group for their remaining turnin action.
  local pen=c.groupRequired and c.stage~="turnin" and ns.db.groupPenalty or 0
  return c.xp*mul*(1-pen)
end
-- 0 漏交 / 1 紧急或预测掉经验 / 2 高价值漏做 / 3 遗留可交 / 4 普通动作
R.ORDINARY=4
function R:Priority(c)
  local f=c.flags or {}
  if f.forgotten then return 0 end
  if c.urgentTurnin or (c.stage=="progress" and f.decayBeforeTurnin) then return 1 end
  if c.highValueMissed then return 2 end
  if c.legacyTurnin then return 3 end
  return 4
end
function R:Less(a,b)
  local pa,pb=self:Priority(a),self:Priority(b)
  if pa~=pb then return pa<pb end
  if pa==0 and (a.stage=="turnin")~=(b.stage=="turnin") then return a.stage=="turnin" end
  if pa<=1 and (not not (a.flags.urgent or a.flags.gray))~=(not not (b.flags.urgent or b.flags.gray)) then return (a.flags.urgent or a.flags.gray)==true end
  if (a.score~=nil)~=(b.score~=nil) then return a.score~=nil end
  if a.score~=b.score and a.score and b.score then return a.score>b.score end
  local ai,bi=a.routeIndex or 1e9,b.routeIndex or 1e9
  if ai~=bi then return ai<bi end
  local ad,bd=a.distance or math.huge,b.distance or math.huge
  if ad~=bd then return ad<bd end
  return a.key<b.key
end
local function overlap(a,b)
  if a.key==b.key then return true end
  if a.kind=="dungeon" and b.kind=="dungeon" and a.d.instanceID==b.d.instanceID then return true end
  if a.kind=="dungeon" and b.questId and a.questIDs[b.questId] then return true end
  if b.kind=="dungeon" and a.questId and b.questIDs[a.questId] then return true end
  return false
end
function R:Top3(candidates)
  -- Hostile-capital dungeons are listed (grey) but never surface or use the dungeon slot.
  local function surface(c) return c.eligible and not c.hostile and (c.stage~="turnin" or c.urgentTurnin or c.legacyTurnin) end
  local nextRXP
  for _,c in ipairs(candidates) do
    c.score=self:Effective(c)
    if surface(c) and c.rxp and c.future and (not nextRXP or c.routeIndex<nextRXP.routeIndex) then nextRXP=c end
  end
  local reference=nextRXP and nextRXP.score
  local eligible={}
  for _,c in ipairs(candidates) do
    c.highValueMissed=c.missed and c.xp~=nil and (c.xp>=ns.db.highValueXP or (reference and c.score and c.score>=reference)) or false
    if surface(c) then eligible[#eligible+1]=c end
  end
  table.sort(eligible,function(a,b) return self:Less(a,b) end)
  local top={}; local dungeonCount=0
  local function fits(c)
    if c.kind=="dungeon" and dungeonCount>=ns.db.maxDungeonsInTop3 then return false end
    for _,other in ipairs(top) do if overlap(c,other) then return false end end
    return true
  end
  for _,c in ipairs(eligible) do
    if #top<3 and fits(c) then top[#top+1]=c; if c.kind=="dungeon" then dungeonCount=dungeonCount+1 end end
  end
  -- Preserve forgotten quests, urgent hand-ins and high-value misses. Quiet
  -- planned-later hand-ins stay in the collapsed section, even for reservation.
  if ns.db.reserveRXP and nextRXP then
    local found=false; for _,c in ipairs(top) do if c.key==nextRXP.key then found=true end end
    if not found then
      local replace
      for i=#top,1,-1 do if self:Priority(top[i])>=3 then replace=i; break end end
      if #top<3 then top[#top+1]=nextRXP
      elseif replace then top[replace]=nextRXP end
      local inserted=false
      for _,c in ipairs(top) do if c==nextRXP then inserted=true end end
      if inserted then
        -- Route reservation outranks an overlapping ordinary dungeon action.
        for i=#top,1,-1 do if top[i]~=nextRXP and overlap(top[i],nextRXP) then table.remove(top,i) end end
        dungeonCount=0
        for _,c in ipairs(top) do if c.kind=="dungeon" then dungeonCount=dungeonCount+1 end end
        for _,c in ipairs(eligible) do
          if #top<3 and fits(c) then top[#top+1]=c; if c.kind=="dungeon" then dungeonCount=dungeonCount+1 end end
        end
      end
    end
  end
  table.sort(top,function(a,b) return self:Less(a,b) end)
  return top,nextRXP,eligible
end
