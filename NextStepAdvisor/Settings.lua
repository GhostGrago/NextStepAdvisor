local _,ns=...
local S={specs={},groups={}};ns.Settings=S
local current
local function group(name,collapsed)
 current={name=name,collapsed=collapsed or false,specs={}}
 S.groups[#S.groups+1]=current
end
local function option(key,label,lo,hi,step,extra)
 local spec={key=key,label=label,lo=lo,hi=hi,step=step or 1,group=current.name}
 for k,v in pairs(extra or {}) do spec[k]=v end
 S.specs[#S.specs+1]=spec; current.specs[#current.specs+1]=spec
end
local PCT={percent=true}
group('排序')
option('groupPenalty','组队扣分',0,1,.05,PCT)
option('xpNotAcceptedMul','未接经验系数',0,1,.1,PCT);option('xpInProgressMul','进行中经验系数',0,1,.1,PCT);option('xpTurninMul','可交经验系数',0,1,.1,PCT)
option('highValueXP','高价值经验',0,10000,100)
option('nearbyYards','附近距离（码）',0,5000,50)
option('questLogWarn','日志将满提示阈值',1,25)
group('RXP')
option('reserveRXP','保留 RXP 建议');option('rxpSkipHints','显示 RXP 跳步提示')
option('rxpLookahead','RXP 向前步数',1,100);option('rxpLookbehind','RXP 向后步数',0,100)
option('rxpNearSteps','RXP 附近步数',0,10);option('onRouteSteps','顺路：后续步数',0,20)
group('浮窗')
option('overlay.show','显示浮窗');option('overlay.locked','锁定浮窗');option('overlay.scale','浮窗缩放',.6,2,.05)
option('overlay.opacity','浮窗透明度',.15,1,.01);option('overlay.hideInCombat','战斗中隐藏浮窗（仍实时计算）')
option('overlay.width','浮窗宽度',240,480,10);option('overlay.height','浮窗高度',110,360,10)
option('minimap.hide','隐藏小地图按钮')
group('箭头')
option('arrow','显示箭头');option('arrowAutoNext','到达后自动下一步');option('arrowArriveYards','到达半径（码）',5,200,5)
group('补给')
option('ammoThreshold','弹药警戒值',0,10000,50);option('petFoodThreshold','宠物食物警戒值',0,200)
option('bagFreeThreshold','背包空格警戒值',0,100);option('vendorYards','商人搜索距离',0,20000,100)
group('副本')
option('maxDungeonsInTop3','前三最多副本',0,3);option('dungeonPrompt','副本准备提示')
option('dungeonBelow','副本低于角色等级',0,20);option('dungeonAbove','副本高于角色等级',0,20)
option('hideHostileDungeons','隐藏敌对主城副本（默认灰显）')
option('groupIntent','可能组队，副本任务默认保留')
group('路线')
option('routeWalkWeight','跑图权重',.5,10,.5);option('routeFlyWeight','飞行权重',.5,10,.5);option('routeBoatWeight','船/飞艇权重',.5,10,.5)
group('高级',true)
option('rxpRawScanLimit','RXP 原始扫描上限',25,1000,25);option('maxItemRequests','物品请求上限',1,100)
option('loadGIPlan','按需加载 GI Plan');option('nativeQuestXP','用游戏任务日志里的经验');option('questieXPScale','Questie 经验倍率',1,3,.1);option('debug','调试信息')
-- Keys whose change does not affect ranking: no rebuild is queued for them.
local PRESENTATION={['overlay.show']=true,['overlay.locked']=true,['overlay.scale']=true,['overlay.opacity']=true,
 ['overlay.hideInCombat']=true,['overlay.width']=true,['overlay.height']=true,['minimap.hide']=true,arrow=true,
 arrowAutoNext=true,arrowArriveYards=true,debug=true,routeWalkWeight=true,routeFlyWeight=true,routeBoatWeight=true,
 ammoThreshold=true,petFoodThreshold=true,bagFreeThreshold=true,vendorYards=true}
local function field(key)
 local a,b=key:match('^(%w+)%.(%w+)$')
 if a then return ns.db[a],b end
 return ns.db,key
end
local function default(key)
 local a,b=key:match('^(%w+)%.(%w+)$')
 if a then return ns.defaults[a][b] end
 return ns.defaults[key]
end
function S:Spec(key) for _,s in ipairs(self.specs) do if s.key==key then return s end end end
function S:Get(key) local t,k=field(key);return t[k] end
function S:Format(spec,value)
 if not spec.lo then return value and '开' or '关' end
 value=tonumber(value) or 0
 if spec.percent then return ('%d%%'):format(math.floor(value*100+.5)) end
 if spec.step<1 then return (('%.2f'):format(value):gsub('0+$',''):gsub('%.$','')) end
 return tostring(math.floor(value+.5))
end
function S:Normalize(spec,value)
 if spec.lo then
  value=tonumber(value);if not value or value~=value then return nil end
  if spec.percent and value>1 then value=value/100 end -- 20 means 20%
  value=math.max(spec.lo,math.min(spec.hi,value))
  return tonumber(('%.6f'):format(spec.lo+math.floor((value-spec.lo)/spec.step+.5)*spec.step))
 end
 return value==true or value==1
end
-- Commit one value. Cheap: validate, apply presentation, mark dirty; the normal
-- debounced flush rebuilds once (no per-tick Rebuild / Overlay:Apply storm).
function S:Set(key,value)
 local spec=self:Spec(key)
 if not spec then return end
 value=self:Normalize(spec,value)
 if value==nil then return end
 local t,k=field(key)
 if t[k]==value then return end
 t[k]=value
 ns.ValidateSettings()
 if key:find('^overlay%.') then ns.Overlay:Apply() end
 if key=='minimap.hide' then ns.Minimap:Update() end
 if key=='arrow' then
  if not ns.db.arrow then if ns.Arrow.frame then ns.Arrow.frame:Hide() end else ns.Arrow:Sync(ns.Advisor.result or {}) end
 end
 if not PRESENTATION[key] then ns.MarkDirty('all') else ns.MarkDirty('supplies') end
 self.commits=(self.commits or 0)+1
 ns.UI:Refresh()
end
function S:ResetGroup(name)
 for _,g in ipairs(self.groups) do
  if g.name==name or name==nil then
   for _,spec in ipairs(g.specs) do self:Set(spec.key,default(spec.key)) end
  end
 end
end
