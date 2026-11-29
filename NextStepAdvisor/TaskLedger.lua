-- One row per currently accepted quest. Read-only decisions, never gameplay actions.
local _,ns=...
local L={order={'turnin','now','dungeon','hold','drop','review'},labels={
 turnin='可交付',now='优先做',dungeon='副本保留',hold='暂存',drop='清理候选',review='待核实'}}
ns.TaskLedger=L
function L:CurrentIDs()
 local out={}; local A=ns.AdapterRXP
 if not A or not A:IsReady() then return out end
 local guide=RXP.currentGuide
 local index,trusted=A.ResolveCurrent(guide.steps,RXPCData or {})
 if not trusted then return out end
 local step=guide.steps[index]
 if not A:StepShown(step,guide) then return out end
 for _,el in ipairs(type(step)=='table' and step.elements or {}) do
  if type(el)=='table' and tonumber(el.questId) and (el.tag=='accept' or el.tag=='complete' or el.tag=='turnin') then
   out[tonumber(el.questId)]=true
  end
 end
 return out
end
function L:Build(log,advice,res)
 local out={total=0,rows={},counts={},groups={},source='current quest log',
  caution='classification is advice; cleanup requires explicit selection and confirmation'}
 local byAdvice,byCandidate,seen={},{},{}
 local currentIDs=(res and res.currentTaskIDs) or self:CurrentIDs()
 for _,key in ipairs(self.order) do out.counts[key]=0; out.groups[key]={} end
 for _,e in ipairs(advice or {}) do byAdvice[e.questId]=e end
 for _,c in ipairs((res and res.candidates) or {}) do
  if c.kind=='quest' and c.questId then byCandidate[c.questId]=c end
 end
 for _,q in ipairs(log or {}) do
  local id=tonumber(q.id)
  if id and id>0 and not seen[id] then
   seen[id]=true
   local e,c=byAdvice[id],byCandidate[id]
   local row={id=id,title=q.title or ('任务 '..id),level=q.level,complete=q.complete==true,
    failed=q.failed==true,statusUnknown=q.statusUnknown or nil}
   if e then
    row.cleanupTier=e.tier; row.progress=e.progress and {done=e.progress.done,total=e.progress.total} or nil
    row.xp=e.xp; row.xpSource=e.xpSource; row.rxpFutureKnown=e.rxpFutureKnown; row.rxpFutureUse=e.rxpFutureUse
   end
   local frac=row.progress and row.progress.total>0 and row.progress.done/row.progress.total
   local category,reason
   if q.complete then category,reason='turnin','目标已完成，优先顺路交付；不是自动放弃对象'
   elseif e and e.tier==ns.Abandon.DROP then category,reason='drop',e.reason
   elseif e and e.dungeon and (ns.db.groupIntent~=false or e.tier==ns.Abandon.KEEP) then
    category,reason='dungeon','副本任务：合并同趟目标评估，不只按任务等级或打怪经验删任务'
   elseif not q.failed and (currentIDs[id] or (c and res and res.nextRXP and c.questId==res.nextRXP.questId and c.eligible)) then
    category,reason='now','当前下一项可执行的 RXP 任务，符合主路线'
   elseif not q.failed and frac and frac>=0.7 and (not e or e.tier~=ns.Abandon.DROP) then
    category,reason='now','目标计数完成比例较高，顺路优先评估；剩余难度和跨区成本另核对'
   elseif e and (e.rxpFutureUse or e.tier==ns.Abandon.KEEP) then
    category,reason='hold',e.reason or '后续指南或任务链仍有价值，暂时保留'
   else category,reason='review',e and e.reason or '资料尚未齐，不把未知收益当成没有价值' end
   row.category=category; row.label=self.labels[category]; row.reason=reason
   out.total=out.total+1; out.rows[#out.rows+1]=row
   out.groups[category][#out.groups[category]+1]=row; out.counts[category]=out.counts[category]+1
  end
 end
 for _,g in pairs(out.groups) do table.sort(g,function(a,b) return a.id<b.id end) end
 table.sort(out.rows,function(a,b) return a.id<b.id end)
 return out
end
function L:Snapshot(board)
 if type(board)~='table' then return nil end
 return ns.Copy({total=board.total,counts=board.counts,rows=board.rows,source=board.source,caution=board.caution})
end
