-- Hand-maintained lookup aliases, not source dungeon datasets.
local _,ns=...
local K={entries={},aliases={},unmapped={}}; ns.DungeonKeys=K
local function add(iid,wing,aliases)
  local key=tostring(iid)..":"..wing
  K.entries[key]={key=key,instanceID=iid,wing=wing}
  for _,s in ipairs(aliases) do K.aliases[s:lower()]=key end
end
add(389,"main",{"ragefire","rfc","ragefire-chasm","ragefire_chasm","Ragefire Chasm"})
add(3065,"main",{"hallofthanes","thanes","hall-of-thanes","hall_of_thanes","Hall of Thanes","The Hall of Thanes","Halls of Thane"})
add(2999,"main",{"ruinsoflordaeron","lordaeron","ruins-of-lordaeron","ruins_of_lordaeron","Ruins of Lordaeron"})
add(36,"main",{"deadmines","dm","the-deadmines","the_deadmines","The Deadmines","Deadmines"})
add(43,"main",{"wailingcaverns","wc","wailing-caverns","wailing_caverns","Wailing Caverns"})
add(33,"main",{"shadowfang","sfk","shadowfang-keep","shadowfang_keep","Shadowfang Keep"})
add(2998,"main",{"excavationsite","excavation","excavation-site","excavation_wetlands","Wetlands Excavation","Excavation Site: Wetlands"})
add(48,"main",{"blackfathom","bfd","blackfathom-deeps","blackfathom_deeps","Blackfathom Deeps"})
add(34,"main",{"stockade","stocks","the-stockade","the_stockade","The Stockade","The Stockades","Stormwind Stockade"})
add(2959,"main",{"dalaran","city-of-dalaran","city_of_dalaran","City of Dalaran"})
add(47,"main",{"razorfenkraul","rfk","razorfen-kraul","razorfen_kraul","Razorfen Kraul"})
add(90,"main",{"gnomeregan","Gnomeregan"})
add(189,"gy",{"sm_graveyard","scarlet-monastery-graveyard","Scarlet Monastery Graveyard","Scarlet Monastery: Graveyard"})
add(189,"lib",{"sm_library","scarlet-monastery-library","Scarlet Monastery Library","Scarlet Monastery: Library"})
add(189,"arm",{"sm_armory","scarlet-monastery-armory","Scarlet Monastery Armory","Scarlet Monastery: Armory"})
add(189,"cat",{"sm_cathedral","scarlet-monastery-cathedral","Scarlet Monastery Cathedral","Scarlet Monastery: Cathedral"})
add(2970,"main",{"drownedcity","drowned","the-drowned-city","the_drowned_city","The Drowned City","The Sunken City"})
add(129,"main",{"razorfendowns","rfd","razorfen-downs","razorfen_downs","Razorfen Downs"})
add(3039,"main",{"kroldok","crodok","kroldok_stronghold","Krol'dok Stronghold","Crodok Hold"})
add(70,"main",{"uldaman","Uldaman"})
add(209,"main",{"zulfarrak","zf","zul_farrak","Zul'Farrak","Zul Farrak"})
add(2994,"main",{"alcazprison","alcaz","alcaz_prison","Alcaz Prison","Alcaz Island Prison"})
add(349,"main",{"maraudon","Maraudon"})
add(109,"main",{"sunkentemple","sunken","st","sunken-temple","sunken_temple","Sunken Temple","The Temple of Atal'Hakkar"})
add(230,"main",{"blackrockdepths","brd","blackrock-depths","blackrock_depths","Blackrock Depths"})
add(229,"lower",{"lowerblackrock","lbrs","lower-blackrock-spire","lower_blackrock_spire","Lower Blackrock Spire"})
add(229,"upper",{"upperblackrock","ubrs","upper-blackrock-spire","upper_blackrock_spire","Upper Blackrock Spire"})
add(2974,"main",{"blackmawhold","blackmaw","blackmaw_hold","Blackmaw Hold","Blackthroat Keep"})
add(3001,"main",{"shapersterrace","shapers","shapers_terrace","Shaper's Terrace","The Shaper's Terrace"})
add(429,"east",{"diremaul_east","dire-maul-east","dire_maul_east","Dire Maul East"})
add(429,"west",{"diremaul_west","dire-maul-west","dire_maul_west","Dire Maul West"})
add(429,"north",{"diremaul_north","dire-maul-north","dire_maul_north","Dire Maul North"})
add(289,"main",{"scholomance","Scholomance"})
add(329,"main",{"stratholme-main-gate","stratholme_main","Stratholme Main Gate"})
add(329,"service",{"stratholme-service-gate","stratholme_service","Stratholme Service Gate"})
local shared={
  scarlet={"189:gy","189:lib","189:arm","189:cat"},
  diremaul={"429:east","429:west","429:north"},
  stratholme={"329:main","329:service"}
}
shared["scarlet monastery"]=shared.scarlet
shared["dire maul"]=shared.diremaul
function K:Resolve(value,iid,wing)
  local exact=self.aliases[tostring(value):lower()]
  if exact then return {exact} end
  local group=shared[tostring(value):lower()]
  if group then return ns.Copy(group),true end
  local key=tostring(iid)..":"..tostring(wing or "main")
  if self.entries[key] then return {key} end
end
function K:Unknown(source,value) self.unmapped[source..": "..tostring(value)]=true end
function K:Audit()
  local function one(source,value,iid)
    if value and not self:Resolve(value,iid) then self:Unknown(source,value) end
  end
  for _,d in ipairs(ns.Fallback.dungeons or {}) do one("Fallback",d.k) end
  local f=type(ForeverDungeonRoutes)=="table" and ForeverDungeonRoutes
  for _,d in ipairs(f and f.Dungeons or {}) do if not d.raid then one("ForeverDungeonRoutes",d.key,d.instanceID) end end
  local g=type(GearInsightForever)=="table" and GearInsightForever
  local dq=g and rawget(g,"DQ")
  for _,d in ipairs(dq and dq.dungeons or {}) do
    if not self:Resolve(d.k) and not self:Resolve(d.n) then self:Unknown("GearInsight_Forever",d.k or d.n) end
  end
  local idx=g and rawget(g,"LootIdx")
  for _,d in ipairs(idx and idx.d or {}) do one("GearInsight loot index",d[2]) end
  local df=ns.AdapterDF:IsReady() and DF_NS
  for _,d in ipairs(df and df.DungeonData and df.DungeonData.dungeons or {}) do one("DungeonsForever",d.id) end
end
