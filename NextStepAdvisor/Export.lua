local _,ns=...
local E={}; ns.Export=E
function E:PrepareReview()
 if ns.Compat.Combat() then ns.Print('脱战后再准备完整评估快照。'); return false end
 ns.MarkDirty('all'); ns.Flush()
 local ok,data=ns.Snapshot:Capture('review-request')
 if not ok then ns.Print('评估快照尚未就绪。');return false end
 ns.Print('评估快照 #'..tostring(data.sequence)..' 已在内存准备；请 /reload 或正常退出后让我读取。尚未调用 AI。')
 return true,data
end
function E:Save()
 local r=ns.Advisor.result
 if not r then ns.Print("请先在非战斗状态打开面板并刷新。"); return end
 -- Export is deliberately whitelisted. No source tables, names, locations, guide text,
 -- loot or DF-derived task records can enter SavedVariables.
 -- Never exported: XR flight nodes/converted coordinates, route caches, DF/GI payloads.
 local data={schemaVersion=2,addonVersion=ns.VERSION,level=r.level,stale=next(ns.dirty)~=nil,top={},sources={}}
 for i,c in ipairs(r.top) do
  if c.kind=="quest" and not c.provenanceDF then
   data.top[#data.top+1]={rank=i,questId=c.questId,action=c.action,xp=c.xp,score=c.score,flags=ns.Copy(c.flags)}
  else data.top[#data.top+1]={rank=i,omitted=true} end
 end
 for _,a in ipairs(ns.adapters) do
  data.sources[#data.sources+1]={name=a.name,version=ns.Compat.Version(a.name),ready=a:IsReady()}
 end
 data.candidates={}
 for _,c in ipairs(r.candidates) do
  if c.kind=="quest" and not c.provenanceDF then data.candidates[#data.candidates+1]={questId=c.questId,action=c.action,xp=c.xp,score=c.score,flags=ns.Copy(c.flags)} end
 end
 ns.db.export=data
 ns.Print("已写入角色存档，需 /reload 后在 WTF 中查看（仅本插件摘要；副本及受限来源内容未导出）。")
end
