local _,ns=...
local X={}; ns.RXPCheck=X
function X:Scan(baseIndex)
  local rows,guide,step,timing,present,nearZones=ns.AdapterRXP:Scan()
  local journey=ns.AdapterQuestie:LastJourneyEvent()
  local out,byID={},{}
  for _,row in ipairs(rows) do
    local c=ns.Quests:Candidate(row.questId,baseIndex[row.questId],row)
    ns.Quests:ApplyTiming(c,timing and timing[row.questId],row.plannedLevel)
    c.flags.rxpSkipped=row.skipped or nil
    -- 0.6.2: current/upcoming accept the player cannot actually take yet.
    if row.tag=="accept" and not row.past and row.shown==true then
      c.acceptBlock=ns.Quests:AcceptBlock(row.questId,journey)
    end
    if journey[row.questId]=="Abandon" and not ns.Quests:InLog(row.questId) and not ns.Quests:IsDone(row.questId) then c.flags.abandoned=true end
    if row.past and row.tag=="accept" and not ns.Quests:InLog(row.questId) and not ns.Quests:IsDone(row.questId) then c.flags.missed=true end
    c.missed=not ns.Quests:InLog(row.questId) and not ns.Quests:IsDone(row.questId) and
      (c.flags.missed or c.flags.abandoned or c.flags.rxpSkipped)
    c.future=row.timingKnown~=false and not row.past and row.shown==true and c.eligible
    local prev=byID[row.questId]
    if not prev then
      out[#out+1]=c; byID[row.questId]=c
    else
      for k,v in pairs(c.flags) do if k=="missed" or k=="abandoned" or k=="rxpSkipped" then prev.flags[k]=v end end
      prev.missed=prev.missed or c.missed
      prev.acceptBlock=prev.acceptBlock or c.acceptBlock
      -- A later accept can make an earlier in-window completion actionable.
      if not prev.eligible and c.eligible then
        local f=prev.flags; for k,v in pairs(c) do prev[k]=v end
        prev.flags.missed=f.missed; prev.flags.abandoned=f.abandoned; prev.flags.rxpSkipped=f.rxpSkipped
        prev.missed=f.missed or f.abandoned or f.rxpSkipped
      end
      if c.future and (not prev.future or c.routeIndex<prev.routeIndex) then prev.routeIndex=c.routeIndex end
      prev.future=prev.future or c.future
    end
  end
  return out,guide,step,timing,present,nearZones
end
-- 0.6.3 RXP 跳步提示 (read-only). Walks the current RXP guide from the current step over
-- shown steps only and judges every accept / turnin / complete element with
-- Quests:StepBlock. A step is skippable when it has quest elements and all of them are
-- skippable; steps without quest elements (travel, train, xp...) count as doable.
--   entry.raw = position in RXP.currentGuide.steps (what RXP.SetStep expects, GuideWindow.lua:755)
--   entry.n   = number painted in the RXP window (step.index, see AdapterRXP.DisplayNumber)
local EVAL_MAX,SHOW,DISPLAY_MAX=40,5,6
local function questTitle(id) return ns.AdapterQuestie:Field(id,"name") or ("任务 "..tostring(id)) end
local function evaluate(s,i,accepted,journey)
  local e={raw=i,n=ns.AdapterRXP.DisplayNumber(s,i),step=s,quests={},hints={}}
  local any,doable,unverified,active=false,false,nil,nil
  for _,el in ipairs(type(s.elements)=="table" and s.elements or {}) do
    local id=type(el)=="table" and tonumber(el.questId)
    local tag=type(el)=="table" and el.tag
    if id and id>0 and (tag=="accept" or tag=="turnin" or tag=="complete") then
      any=true
      local prior=accepted[id]
      local b=ns.Quests:StepBlock(id,tag,prior==true,type(prior)=="table" and prior or nil,journey)
      if tag=="accept" then
        -- A doable (or not provably blocked) accept makes later turnin/complete steps pending.
        if b==nil or not b.skip then accepted[id]=true elseif prior~=true then accepted[id]=b end
      end
      local seen=false; for _,q in ipairs(e.quests) do if q==id then seen=true end end
      if not seen then e.quests[#e.quests+1]=id end
      if b==nil then doable=true
      else
        b.questId=id; e.hints[#e.hints+1]=b
        if b.kind=="unverified" then unverified=unverified or b elseif not b.skip then active=active or b end
      end
    end
  end
  local names={}
  for k,id in ipairs(e.quests) do if k<=2 then names[#names+1]=questTitle(id) end end
  e.title=table.concat(names,"、")..(#e.quests>2 and " 等" or "")
  e.skip=false
  if not any then e.kind="none"; return e end
  if doable then e.kind="doable"; return e end
  local p=unverified or active
  if p then e.kind=p.kind; e.tag=p.tag; e.reason=p.detail; return e end
  p=e.hints[1]
  e.kind=p.kind; e.tag=p.tag; e.reason=p.detail; e.skip=true
  for _,h in ipairs(e.hints) do
    if h.later then e.later=true; e.requiredLevel=math.max(e.requiredLevel or 0,h.requiredLevel or 0) end
  end
  if #e.hints>1 then e.reason=e.reason.."；本步另 "..(#e.hints-1).." 项也做不了" end
  return e
end
function X:StepHints()
  local A=ns.AdapterRXP
  local h={ready=false,trusted=false,entries={},display={},covered={},chain=0}
  if not A:IsReady() then return h end
  local g=RXP.currentGuide; local steps=g.steps
  local cur,trusted=A.ResolveCurrent(steps,RXPCData or {})
  h.ready=true; h.trusted=trusted; h.guide=g.displayName or g.name or "RXP"; h.total=#steps
  h.setStep=type(RXP.SetStep)=="function"
  -- Unknown position (stepId mismatch): no claims, no jump.
  if not trusted or #steps==0 then h.untrusted=true; return h end
  local journey=ns.AdapterQuestie:LastJourneyEvent()
  local accepted={}
  local open,reachedEnd,count=true,true,0
  for i=cur,#steps do
    local s=steps[i]
    if type(s)=="table" and A:StepShown(s,g) then
      count=count+1
      local e=evaluate(s,i,accepted,journey)
      h.entries[#h.entries+1]=e
      if open then
        if e.skip then h.chain=h.chain+1 else open=false; if h.chain>0 then h.jump=e end end
      end
      if count>=EVAL_MAX or (not open and count>=SHOW) then reachedEnd=(i>=#steps); break end
    end
  end
  h.current=h.entries[1]
  h.currentSkip=h.current~=nil and h.current.skip
  -- Every remaining shown step of this chapter is skippable.
  h.noneLeft=open and reachedEnd and h.chain>0
  local limit=math.max(SHOW,h.chain+1)
  local hidden=0
  for k,e in ipairs(h.entries) do
    if k<=limit and e.tag and e.kind~="unverified" then
      if #h.display<DISPLAY_MAX then
        h.display[#h.display+1]=e
        for _,id in ipairs(e.quests) do h.covered[id]=true end
      else hidden=hidden+1 end
    end
  end
  h.more=hidden>0 and hidden or nil
  local later={}
  for k,e in ipairs(h.entries) do
    if k<=h.chain and e.later then later[#later+1]="第 "..e.n.." 步 "..tostring(e.requiredLevel).." 级" end
  end
  h.laterNote=#later>0 and ("（等级不足的步到级后回来做："..table.concat(later,"、").."）") or ""
  return h
end
-- /nsa rxpskip and the 建议-page button: the ONLY place that may move RXP, and only on a
-- user's command/click. Public API only: RXP.SetStep(rawIndex) (GuideWindow.lua:755, which
-- saves progress itself). Never writes RXP saved variables, never auto-runs, refuses in combat.
function X:Advance(source)
  local P=ns.Print
  if ns.Compat.Combat() then P("战斗中不让 RXP 跳步；脱战后再试。"); return false,"combat" end
  ns.Quests:ReadLog()
  local h=self:StepHints()
  self.lastAdvance={source=source,result=nil}
  if not h.ready then P("RXP 未加载或没有当前指南，无法跳步。"); self.lastAdvance.result="rxp"; return false,"rxp" end
  if h.untrusted then P("RXP 当前步无法确认（步骤 ID 不匹配），不跳步。"); self.lastAdvance.result="untrusted"; return false,"untrusted" end
  if h.chain==0 then
    P("当前第 "..tostring(h.current and h.current.n or "?").." 步可以做，不需要跳。"); self.lastAdvance.result="doable"; return false,"doable"
  end
  if not h.jump then
    if h.noneLeft then P("本章已无下一步可做：剩下 "..h.chain.." 步都可跳过；没有跳步，请在 RXP 里换下一本指南。")
    else P("后面连续 "..h.chain.." 步都可跳过，但没找到下一可做步；没有跳步。") end
    self.lastAdvance.result="none"; return false,"none"
  end
  local target=h.jump
  if type(RXP.SetStep)~="function" then
    P("RXP 没有公开的 SetStep：只提示——可直接跳到第 "..target.n.." 步，请在 RXP 窗口里手动选。"..h.laterNote)
    self.lastAdvance.result="api"; return false,"api"
  end
  if RXP.currentGuide.steps[target.raw]~=target.step then P("RXP 指南刚变化，没有跳步；请再试一次。"); self.lastAdvance.result="changed"; return false,"changed" end
  local ok,err=pcall(RXP.SetStep,target.raw)
  if not ok then P("RXP 跳步失败："..tostring(err)); self.lastAdvance.result="error"; return false,"error" end
  P("已让 RXP 跳到第 "..target.n.." 步（跳过 "..h.chain.." 步）。"..h.laterNote)
  self.lastAdvance.result="ok"
  ns.MarkDirty("rxp")
  return true,"ok"
end
