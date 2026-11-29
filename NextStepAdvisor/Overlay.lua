-- Independent compact HUD: Blizzard assets only. Ordinary (non-secure) frame, so it
-- updates in combat too (0.6.1); hideInCombat is a visibility option only.
local _,ns=...
local O={cache={}}; ns.Overlay=O
local C=ns.Compat
local function save(f)
 local p,_,rp,x,y=f:GetPoint(); local s=ns.db.overlay
 s.p,s.rp,s.x,s.y=p,rp,x,y
 if f.GetWidth then s.width=f:GetWidth(); s.height=f:GetHeight() end
end
function O:IsShown() return self.frame and self.frame:IsShown() or false end
function O:Wanted() return ns.db and ns.db.overlay.show end
function O:Init()
 if self.frame then return end
 local f=CreateFrame("Frame","NextStepAdvisorOverlay",UIParent,BackdropTemplateMixin and "BackdropTemplate" or nil)
 self.frame=f; f:SetFrameStrata("MEDIUM"); f:SetClampedToScreen(true); f:EnableMouse(true); f:SetMovable(true)
 f:SetResizable(true)
 if f.SetResizeBounds then f:SetResizeBounds(240,110,480,360)
 elseif f.SetMinResize then f:SetMinResize(240,110); if f.SetMaxResize then f:SetMaxResize(480,360) end end
 f:RegisterForDrag("LeftButton")
 f:SetScript("OnDragStart",function(self) if not ns.db.overlay.locked then self:StartMoving() end end)
 f:SetScript("OnDragStop",function(self) self:StopMovingOrSizing(); save(self) end)
 if f.SetBackdrop then
  f:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",tile=true,tileSize=16,edgeSize=12,insets={left=3,right=3,top=3,bottom=3}})
 end
 local title=CreateFrame("Button",nil,f); title:SetPoint("TOPLEFT",8,-6); title:SetPoint("TOPRIGHT",-60,-6); title:SetHeight(20)
 local text=title:CreateFontString(nil,"OVERLAY","GameFontNormalSmall"); text:SetAllPoints(); text:SetJustifyH("LEFT"); text:SetText("下一步 · "..ns.VERSION)
 self.titleText=text
 title:SetScript("OnClick",function() ns.UI:Open() end)
 -- Header drag is forwarded explicitly, while normal clicks open the full panel.
 title:RegisterForDrag("LeftButton")
 title:SetScript("OnDragStart",function() if not ns.db.overlay.locked then f:StartMoving() end end)
 title:SetScript("OnDragStop",function() f:StopMovingOrSizing(); save(f) end)
 local lock=CreateFrame("Button",nil,f,"UIPanelButtonTemplate"); self.lock=lock
 lock:SetSize(42,18); lock:SetPoint("TOPRIGHT",-8,-6); lock:SetScript("OnClick",function() O:Set("locked",not ns.db.overlay.locked) end)
 self.rows={}
 for i=1,15 do
  local row=CreateFrame("Button",nil,f); row:SetHeight(19); row:SetPoint("TOPLEFT",10,-28-(i-1)*19); row:SetPoint("TOPRIGHT",-10,-28-(i-1)*19)
  row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
  row.text=row:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall"); row.text:SetAllPoints(); row.text:SetJustifyH("LEFT"); row.text:SetWordWrap(false)
  if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp","RightButtonUp") end
  if ns.UI and ns.UI.RegisterOwn then ns.UI.RegisterOwn(row) end
  -- Left: open the panel. Right: dungeon prompt -> 已读; action -> set arrow target.
  row:SetScript("OnClick",function(self,button)
   local entry=self.entry
   if button=="RightButton" then
    if entry and entry.prompt then ns.DungeonPrompt:Dismiss(); O:Update(ns.Advisor.result)
    elseif entry and entry.candidate then ns.Arrow:Select(entry.candidate) end
    return
   end
   ns.UI:Open(entry and entry.candidate,entry and entry.bundle,entry and entry.prompt)
  end)
  row:SetScript("OnEnter",function(self)
   if not self.entry then return end
   GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:ClearLines(); GameTooltip:AddLine(self.entry.tooltip or self.entry.text,1,1,1,true); GameTooltip:Show()
  end)
  row:SetScript("OnLeave",function() GameTooltip:Hide() end)
  self.rows[i]=row
 end
 local grip=CreateFrame("Button",nil,f); self.grip=grip
 grip:SetSize(16,16); grip:SetPoint("BOTTOMRIGHT",-2,2)
 local tex=grip:CreateTexture(nil,"ARTWORK"); tex:SetAllPoints(); tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
 grip:SetScript("OnMouseDown",function() if not ns.db.overlay.locked then f:StartSizing("BOTTOMRIGHT") end end)
 grip:SetScript("OnMouseUp",function() f:StopMovingOrSizing(); save(f); O:Apply() end)
 f:SetScript("OnSizeChanged",function() O:Render() end)
 self:Apply()
end
function O:Apply()
 local f=self.frame; if not f then return end
 local s=ns.db.overlay
 f:SetSize(s.width,s.height); f:SetScale(s.scale)
 if f.SetBackdropColor then f:SetBackdropColor(0.035,0.045,0.065,s.opacity) end
 if f.SetBackdropBorderColor then f:SetBackdropBorderColor(0.4,0.48,0.56,s.opacity) end
 f:ClearAllPoints()
 local ok=pcall(f.SetPoint,f,s.p,UIParent,s.rp,s.x,s.y)
 if not ok then f:ClearAllPoints(); f:SetPoint("CENTER",UIParent,"CENTER",300,80) end
 self.lock:SetText(s.locked and "解锁" or "锁定")
 if s.locked then self.grip:Hide() else self.grip:Show() end
 self:Visibility(); self:Render()
end
function O:Visibility()
 if not self.frame then return end
 local s=ns.db.overlay
 if not s.show or (s.hideInCombat and C.Combat()) then self.frame:Hide() else self.frame:Show() end
end
function O:Set(key,value)
 if ns.defaults.overlay[key]==nil then return end
 ns.db.overlay[key]=value; ns.ValidateSettings(); self:Apply()
 if key=="show" and value then ns.MarkDirty("all"); ns.Flush() end
end
function O:Toggle() self:Set("show",not ns.db.overlay.show) end
function O:ActionText(c)
 local verb=c.kind=='dungeon' and '副本备选' or ({accept='接任务',turnin='交任务',progress='做任务'})[c.stage] or '查看任务'
 local f=c.flags or {}
 local why=(f.forgotten and '路线已过，尚未交付') or (f.plannedAhead and 'RXP计划稍后交') or
  (f.gray and '经验已衰减') or (f.decayBeforeTurnin and '拖后可能掉经验') or
  (f.onRoute and '顺路交付') or (c.legacyTurnin and '当前指南未安排交付') or
  (c.rxp and 'RXP路线相关') or '综合排序备选'
 return verb..'：'..tostring(c.title or '未知任务'),why
end
function O:Update(r)
 local rows,seen={},{}
 local function add(text,tip,c,b,p) rows[#rows+1]={text=text,tooltip=tip,candidate=c,bundle=b,prompt=p} end
 -- Supply warnings merged on one line, e.g. "弹药 120 · 背包剩 2".
 local supply,supplyTip=ns.Supplies:Line()
 if supply then add("|cffffaa55! "..supply.."|r",supplyTip) end
 -- 0.6.3 RXP 跳步提示: one compact line (first tagged step among current + next few);
 -- every listed step with its one-line reason in the tooltip.
 local h=r and r.rxpSkip
 if ns.db.rxpSkipHints and type(h)=="table" and h.trusted and type(h.display)=="table" and #h.display>0 then
  local first=h.display[1]
  local text="|cffff5555["..tostring(first.tag).."]|r 第 "..tostring(first.n).." 步 "..tostring(first.title)
  if h.jump and h.chain>=2 then text=text.." → 可跳到第 "..h.jump.n.." 步"
  elseif h.noneLeft then text=text.." · 本章已无下一步可做" end
  local tip={"RXP 跳步提示（RXP 窗口里的步号）："}
  for _,e in ipairs(h.display) do tip[#tip+1]=ns.UI.StepHintText(e,h).."："..tostring(e.reason) end
  if h.jump and h.chain>=2 then tip[#tip+1]="可直接跳到第 "..h.jump.n.." 步"..(h.laterNote or "")
  elseif h.noneLeft then tip[#tip+1]="本章已无下一步可做" end
  tip[#tip+1]="左键：打开面板；/nsa rxpskip 或面板按钮让 RXP 跳过去（只在你操作时）"
  add(text,table.concat(tip,"\n"))
 end
 -- 0.6.2: one compact line with the short tag; the full reason lives in the tooltip/panel.
 local corr=r and r.corrections
 if type(corr)=="table" and #corr>0 and corr[1].acceptBlock then
  local first=corr[1]
  local tip={"RXP 让你接，但现在接不到："}
  for _,c in ipairs(corr) do
   local b=c.acceptBlock or {}
   tip[#tip+1]="["..tostring(b.tag).."] "..tostring(c.title).."："..tostring(b.detail)
  end
  tip[#tip+1]="左键：打开面板查看"
  add("|cffff5555["..tostring(first.acceptBlock.tag).."]|r "..tostring(first.title)..(#corr>1 and (" 等 "..#corr.." 条") or ""),table.concat(tip,"\n"),first)
 end
 local function quest(c)
  if seen[c.key] then return end; seen[c.key]=true
  local caption,why=self:ActionText(c)
  local p=ns.Bundles:Location(c) or {}; local tip=caption.."\n原因："..why
  if p.npc or p.zone then tip=tip.."\n"..tostring(p.npc or "目标").." / "..tostring(p.zone or "区域未知") end
  if c.distance then tip=tip..(" / 约%.0f码"):format(c.distance) end
  tip=tip.."\n左键：打开面板；右键：设为箭头目标"
  add(caption,tip,c)
 end
 if r then
  -- Urgent hand-ins/orphans remain individual even when a travel bundle exists.
  for _,c in ipairs(r.sorted or {}) do if c.urgentTurnin or (c.flags or {}).forgotten then quest(c) end end
  if r.bundle then
   local tip={r.bundle.title}
   for _,c in ipairs(r.bundle.members) do tip[#tip+1]=c.title; seen[c.key]=true end
   add("顺路组合："..r.bundle.title,table.concat(tip,"\n"),r.bundle.members[1],r.bundle)
  end
  for _,c in ipairs(r.top or {}) do quest(c) end
 end
 local prompts=ns.DungeonPrompt.prompts
 if #prompts>0 then
  local tip={}
  for _,p in ipairs(prompts) do tip[#tip+1]=ns.DungeonPrompt:Details(p) end
  tip[#tip+1]="右键：已读（关闭本次会话的副本提示）"
  add("副本准备："..prompts[#prompts].title..(#prompts>1 and (" 等 "..#prompts.." 个") or ""),table.concat(tip,"\n\n"),nil,nil,true)
 end
 if #rows==0 then add("暂无建议 · 点击打开面板","接交任务和 RXP 翻步会实时刷新（含战斗中）；点击打开完整面板。") end
 self.cache=rows; self:Render()
end
function O:Render()
 if not self.rows then return end
 local height=(self.frame.GetHeight and self.frame:GetHeight()) or ns.db.overlay.height
 local cap=math.max(2,math.min(#self.rows,math.floor((height-42)/19)))
 for i,row in ipairs(self.rows) do
  local entry=self.cache[i]
  if i==cap and #self.cache>cap then
   local tip={}
   for j=i,#self.cache do tip[#tip+1]=self.cache[j].tooltip or self.cache[j].text end
   entry={text="另有 "..(#self.cache-i+1).." 条 · 点击查看",tooltip=table.concat(tip,"\n")}
  end
  row.entry=entry
  if i<=cap and entry then row.text:SetText(entry.text); row:Show() else row:Hide() end
 end
end
