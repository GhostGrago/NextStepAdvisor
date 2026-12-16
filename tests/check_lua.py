"""Optional: python -m pip install lupa; python tests/check_lua.py"""
from pathlib import Path
from lupa.lua51 import LuaRuntime
addon=Path(__file__).resolve().parents[1]/"NextStepAdvisor"
for job in 'MAGE DRUID HUNTER PALADIN PRIEST ROGUE SHAMAN WARLOCK WARRIOR'.split():
    lua=LuaRuntime()
    lua.globals().job=job
    lua.execute("""
    ns={}; SlashCmdList={}; frames={}; active=false; hostile=true
    function print() end
    function CreateFrame()
      local f={events={},RegisterEvent=function(self,k)self.events[k]=true end,
         SetScript=function(self,k,v) self[k]=v end}
      table.insert(frames,f);return f
    end
    function event(k,...) for _,f in ipairs(frames) do if f.events[k] then f:OnEvent(k,...) end end end
    function step() for _,f in ipairs(frames) do if f.OnUpdate then f:OnUpdate(1) end end end
    function LoggingCombat(v)if v~=nil then active=v end;return active end
    function GetCVar()return '1' end
    function GetInstanceInfo()return 'Example','raid',9,nil,nil,nil,nil,249 end
    function GetServerTime()return 1800000000 end
    function UnitGUID()return 'Player-1-AB' end
    function UnitClass()return job,job end
    function GetUnitSpeed()return 7 end
    function UnitPower()return 10 end
    function UnitPowerMax()return 100 end
    function UnitExists()return true end
    function UnitCanAttack()return hostile end
    function UnitCanAssist()return not hostile end
    function GetSpellInfo(id)return tostring(id) end
    function IsSpellInRange()return 1 end
    function issecretvalue(x)return x=='hidden' end
    function UnitName()return "Example" end
    function UnitLevel()return 60 end
    GetZoneText=UnitName;GetSubZoneText=UnitName;GetRealmName=UnitName
    function GetInventoryItemID(_,s)if s==1 then return 42 end end
    C_Timer={After=function(n,fn)fn()end}
    """)
    for line in (addon/'NextStepAdvisor.toc').read_text(encoding='utf-8-sig').splitlines():
        if line.endswith('.lua'):
            lua.execute((addon/line).read_text(encoding='utf-8-sig'),'NextStepAdvisor',lua.globals().ns)
    lua.execute("""
    event('ADDON_LOADED','NextStepAdvisor');event('PLAYER_LOGIN');event('PLAYER_ENTERING_WORLD')
    assert(ns.db.analysisSnapshot.equipment[1].id==42 and active)
    event('ENCOUNTER_START',42,'Example',9,40)
    local v=ns.db.combatReview.open
    step();hostile=false;event('PLAYER_TARGET_CHANGED');step()
    function UnitPower()return 'hidden' end
    function IsSpellInRange()return nil end
    step();event('ENCOUNTER_END',42,'Example',9,40,1)
    local p=v.probe
    assert(p.n==3 and p.lowN==2 and p.shotN==1 and p.meleeN==1 and p.changes==1)
    assert(v.sampleLine:find('NSA80|'..job..'|',1,true) and v.status=='kill')
    SlashCmdList.NSAREVIEW('stats');SlashCmdList.NSAREVIEW('off')
    assert(not active)
    event('ENCOUNTER_START',42,'Example',9,40)
    assert(not ns.db.combatReview.open.probe)
    """)
print('PASS Lua 5.1: 9 classes, hostile/friendly range, unknowns, encounter, gear, off')
