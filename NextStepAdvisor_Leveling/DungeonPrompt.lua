-- Only notification keys/booleans persist. Quest payloads stay in this RAM table.
local _,ns=...
local P={prompts={},pendingLevels={}}; ns.DungeonPrompt=P
function P:Queue(level)
 self.pendingLevel=tonumber(level) or ns.Compat.Level()
 self.pendingLevels[self.pendingLevel]=true
end
function P:PickupLocation(q)
 -- Fill missing fields without losing a higher-priority runtime NPC/zone.
 local out={}
 local function merge(p)
  if type(p)~="table" then return end
  for _,k in ipairs({"npc","zone","map"}) do
   if (out[k]==nil or out[k]=="") and p[k]~=nil and p[k]~="" then out[k]=p[k] end
  end
  if out.x==nil and type(p.x)=="number" and type(p.y)=="number" and p.instance~=nil then
   out.x,out.y,out.instance=p.x,p.y,p.instance
  end
 end
 merge(q.start)
 merge(ns.AdapterGI:QuestStart(q.id))
 merge(ns.AdapterQuestie:Location(q.id,"accept"))
 return next(out) and out or nil
end
function P:Check()
 if ns.Compat.Combat() or not self.pendingLevel then return end
 if not ns.db.dungeonPrompt then self.pendingLevel=nil;self.pendingLevels={};return end
 self.pendingLevel=nil
 local levels=self.pendingLevels; self.pendingLevels={}
 ns.Quests:ReadLog()
 for _,d in ipairs(ns.Dungeons:Build()) do
  -- Same overlap rule as Dungeons:InWindow; use event level even before UnitLevel catches up.
  local entered=false
  for level in pairs(levels) do
   if d.lo and d.hi and d.hi>=level-ns.db.dungeonBelow and d.lo<=level+ns.db.dungeonAbove then entered=true end
  end
  -- Hostile-capital dungeons (Kai: grey only) never fire a prompt.
  if entered and not ns.db.dungeonNotified[d.key] and not ns.Dungeons:Hostile(d) then
   local prompt={key=d.key,title=d.name,quests={}}
   for _,q in ipairs(d.quests or {}) do
    local allowed=ns.Quests:Eligibility(q.id,q)
    if allowed~=false and not ns.Quests:InLog(q.id) and not ns.Quests:IsDone(q.id) then
     local meta=ns.AdapterQuestie:GetQuest(q.id)
     local loc=self:PickupLocation(q)
     prompt.quests[#prompt.quests+1]={id=q.id,title=(meta and meta.name) or q.n or ("任务 "..q.id),location=loc,unknown=allowed==nil}
    end
   end
   self.prompts[#self.prompts+1]=prompt
   ns.db.dungeonNotified[d.key]=true
   ns.Print("副本窗口："..prompt.title.."；待接任务 "..#prompt.quests.."（悬停浮窗或打开面板查看）")
  end
 end
end
-- "已读": drop a prompt (or all) from this session's list; the ledger stays as-is.
function P:Dismiss(key)
 for i=#self.prompts,1,-1 do
  if key==nil or self.prompts[i].key==key then table.remove(self.prompts,i) end
 end
end
function P:Details(p)
 local out={p.title.."：提前接取"}
 for _,q in ipairs(p.quests) do
  local loc=q.location or {}
  out[#out+1]=q.title.." · "..tostring(loc.npc or "接取者未知").." / "..tostring(loc.zone or "区域未知")..(q.unknown and "（资格待核实）" or "")
 end
 if #p.quests==0 then out[#out+1]="暂无未接任务；已接/已完成/受阻任务已排除。" end
 return table.concat(out,"\n")
end
