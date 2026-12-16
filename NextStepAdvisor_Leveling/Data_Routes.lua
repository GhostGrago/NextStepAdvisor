-- Original compact public-geography graph (our own list of classic zone borders).
-- No addon source data, no transcribed run routes, no timing weights.
local _,ns=...
local D={nodes={},edges={},aliases={},order={}}; ns.RouteData=D
local function zone(id,zh,en,extra)
 D.nodes[id]={id=id,name=zh,zone=zh};D.aliases[id]=id;D.aliases[zh]=id;D.aliases[en]=id
 D.order[#D.order+1]=id
 for _,alias in ipairs(extra or {}) do D.aliases[alias]=id end
end
-- Kalimdor
zone('org','奥格瑞玛','Orgrimmar');zone('durotar','杜隆塔尔','Durotar')
zone('barrens','贫瘠之地','The Barrens',{'Barrens'});zone('mulgore','莫高雷','Mulgore');zone('tb','雷霆崖','Thunder Bluff')
zone('ashenvale','灰谷','Ashenvale');zone('stonetalon','石爪山脉','Stonetalon Mountains')
zone('desolace','凄凉之地','Desolace');zone('feralas','菲拉斯','Feralas');zone('needles','千针石林','Thousand Needles')
zone('tanaris','塔纳利斯','Tanaris');zone('dustwallow','尘泥沼泽','Dustwallow Marsh')
zone('darkshore','黑海岸','Darkshore');zone('felwood','费伍德森林','Felwood',{'费伍德'})
zone('azshara','艾萨拉','Azshara');zone('ungoro','安戈洛环形山','Un\'Goro Crater',{'安戈洛','Ungoro Crater'})
zone('winterspring','冬泉谷','Winterspring');zone('silithus','希利苏斯','Silithus');zone('moonglade','月光林地','Moonglade')
zone('teldrassil','泰达希尔','Teldrassil');zone('darnassus','达纳苏斯','Darnassus')
-- Eastern Kingdoms
zone('tirisfal','提瑞斯法林地','Tirisfal Glades');zone('uc','幽暗城','Undercity')
zone('silverpine','银松森林','Silverpine Forest');zone('hillsbrad','希尔斯布莱德丘陵','Hillsbrad Foothills',{'希尔斯布莱德'})
zone('alterac','奥特兰克山脉','Alterac Mountains');zone('hinterlands','辛特兰','The Hinterlands',{'Hinterlands'})
zone('wpl','西瘟疫之地','Western Plaguelands');zone('epl','东瘟疫之地','Eastern Plaguelands')
zone('arathi','阿拉希高地','Arathi Highlands');zone('wetlands','湿地','Wetlands');zone('loch','洛克莫丹','Loch Modan')
zone('dun','丹莫罗','Dun Morogh');zone('if','铁炉堡','Ironforge');zone('sw','暴风城','Stormwind City',{'Stormwind'})
zone('elwynn','艾尔文森林','Elwynn Forest');zone('westfall','西部荒野','Westfall');zone('duskwood','暮色森林','Duskwood')
zone('redridge','赤脊山','Redridge Mountains');zone('st v','荆棘谷','Stranglethorn Vale')
zone('badlands','荒芜之地','Badlands');zone('searing','灼热峡谷','Searing Gorge');zone('burning','燃烧平原','Burning Steppes')
zone('deadwind','逆风小径','Deadwind Pass');zone('swamp','悲伤沼泽','Swamp of Sorrows');zone('blasted','诅咒之地','Blasted Lands')
local function hub(id,name,zoneID,faction)
 D.nodes[id]={id=id,name=name,zone=D.nodes[zoneID].zone,faction=faction,hub=true}
end
hub('grom','格罗姆高飞艇塔','st v','Horde');hub('orgTower','奥格瑞玛城外飞艇塔','durotar','Horde')
hub('ucTower','幽暗城外飞艇塔','tirisfal','Horde');hub('booty','藏宝海湾码头','st v')
hub('ratchet','棘齿城码头','barrens');hub('menethil','米奈希尔港','wetlands','Alliance')
hub('theramore','塞拉摩港','dustwallow','Alliance');hub('auberdine','奥伯丁码头','darkshore','Alliance')
hub('rut','鲁瑟兰村码头','teldrassil','Alliance')
local function edge(a,b,dir,back,mode,faction)
 D.edges[#D.edges+1]={a=a,b=b,direction=dir,mode=mode or '跑向',faction=faction}
 D.edges[#D.edges+1]={a=b,b=a,direction=back,mode=mode or '跑向',faction=faction}
end
-- Kalimdor land borders
edge('org','durotar','南','北');edge('durotar','barrens','西','东');edge('barrens','mulgore','西南','东北')
edge('mulgore','tb','北','南');edge('barrens','ashenvale','北','南');edge('barrens','stonetalon','西北','东南')
edge('stonetalon','desolace','西南','东北');edge('desolace','feralas','南','北');edge('barrens','needles','南','北')
edge('needles','tanaris','东南','西北');edge('needles','feralas','西','东');edge('barrens','dustwallow','东','西')
edge('ashenvale','darkshore','西北','东南');edge('ashenvale','felwood','北','南')
edge('ashenvale','stonetalon','西南','东北');edge('ashenvale','azshara','东','西')
edge('felwood','winterspring','东北','西南');edge('felwood','moonglade','北（木喉要塞）','南（木喉要塞）')
edge('tanaris','ungoro','西','东');edge('ungoro','silithus','西','东')
edge('teldrassil','darnassus','西','东')
-- Eastern Kingdoms land borders
edge('uc','tirisfal','北','南');edge('tirisfal','silverpine','西南','东北');edge('silverpine','hillsbrad','南','北')
edge('tirisfal','wpl','东','西');edge('wpl','epl','东','西')
edge('hillsbrad','alterac','北','南');edge('alterac','wpl','北','南')
edge('hillsbrad','hinterlands','东北','西南');edge('hinterlands','arathi','南','北');edge('hinterlands','wetlands','南（经阿拉希）','北（经阿拉希）')
edge('hillsbrad','arathi','东','西');edge('arathi','wetlands','南','北');edge('wetlands','loch','南','北')
edge('loch','dun','西','东');edge('dun','if','东北','西南');edge('sw','elwynn','南','北')
edge('elwynn','westfall','西','东');edge('elwynn','duskwood','南','北');edge('elwynn','redridge','东','西')
edge('duskwood','st v','南','北');edge('duskwood','westfall','西','东');edge('redridge','burning','北','南')
edge('loch','badlands','南','北');edge('badlands','searing','西','东');edge('searing','burning','南（黑石山）','北（黑石山）')
edge('duskwood','deadwind','东','西');edge('deadwind','swamp','东','西');edge('swamp','redridge','北','南')
edge('swamp','blasted','南','北')
-- Public transport hubs (no travel times)
edge('st v','grom','西侧飞艇塔','返回区域',nil,'Horde');edge('durotar','orgTower','城外飞艇塔','返回区域',nil,'Horde')
edge('tirisfal','ucTower','城外飞艇塔','返回区域',nil,'Horde')
edge('grom','orgTower',nil,nil,'飞艇','Horde');edge('grom','ucTower',nil,nil,'飞艇','Horde')
edge('orgTower','ucTower',nil,nil,'飞艇','Horde')
edge('st v','booty','南','北');edge('barrens','ratchet','东','西');edge('booty','ratchet',nil,nil,'船')
edge('wetlands','menethil','西','东',nil,'Alliance');edge('dustwallow','theramore','东','西',nil,'Alliance')
edge('darkshore','auberdine','海岸码头','返回区域',nil,'Alliance');edge('teldrassil','rut','码头','返回区域',nil,'Alliance')
edge('menethil','theramore',nil,nil,'船','Alliance');edge('menethil','auberdine',nil,nil,'船','Alliance')
edge('auberdine','rut',nil,nil,'船','Alliance')
edge('sw','if',nil,nil,'地铁','Alliance')
