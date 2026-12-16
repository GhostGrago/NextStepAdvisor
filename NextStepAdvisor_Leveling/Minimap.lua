-- 小地图按钮（自写，不依赖 LibDBIcon）。左键开关面板，拖动绕小地图移动，/nsa minimap 隐藏。
local _, ns = ...
local M = {}
ns.Minimap = M
local btn

local function place()
  local a = math.rad(ns.db.minimap.angle or 220)
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
end

function M:Init()
  if btn or not Minimap then return end
  btn = CreateFrame("Button", "NextStepAdvisorMinimapButton", Minimap)
  btn:SetSize(31, 31); btn:SetFrameStrata("MEDIUM"); btn:SetFrameLevel(8)
  btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local icon = btn:CreateTexture(nil, "BACKGROUND")
  icon:SetTexture("Interface\\Icons\\Ability_Hunter_Pathfinding"); icon:SetTexCoord(0.05,0.95,0.05,0.95); icon:SetSize(20, 20); icon:SetPoint("CENTER", 0, 1)
  local border = btn:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder"); border:SetSize(53, 53); border:SetPoint("TOPLEFT")
  btn:RegisterForClicks("LeftButtonUp","RightButtonUp")
  btn:RegisterForDrag("LeftButton")
  btn:SetScript("OnClick", function(_,button) if button=="RightButton" then ns.Overlay:Toggle() else ns.UI:Toggle() end end)
  btn:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local s = Minimap:GetEffectiveScale()
      ns.db.minimap.angle = math.deg(math.atan2(cy / s - my, cx / s - mx))
      place()
    end)
  end)
  btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("下一步建议")
    GameTooltip:AddLine("左键：打开/关闭面板", 1, 1, 1)
    GameTooltip:AddLine("右键：打开/关闭浮窗", 1, 1, 1)
    GameTooltip:AddLine("拖动：移动按钮", 1, 1, 1)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  self:Update()
end

function M:Update()
  if not btn then return end
  place()
  if ns.db.minimap.hide then btn:Hide() else btn:Show() end
end
