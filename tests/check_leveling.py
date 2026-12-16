"""Load both real TOCs in a mocked WoW Lua 5.1 runtime."""
from pathlib import Path
from lupa.lua51 import LuaRuntime
root=Path(__file__).resolve().parents[1]
for level,mode,expected in [(25,'auto',True),(59,'auto',True),(60,'auto',False),(60,'on',True),(5,'off',False),(15,'missing',False)]:
    lua=LuaRuntime()
    g=lua.globals()
    g.level=level
    g.mode=mode
    g.expected=expected
    def load(name):
        folder=root/name
        ns=lua.table()
        for path in (folder/(name+'.toc')).read_text(encoding='utf-8-sig').splitlines():
            if path.endswith('.lua'):
                lua.execute((folder/path.replace('\\','/')).read_text(encoding='utf-8-sig'),name,ns)
        g.fire('ADDON_LOADED',name)
        return True
    g.loadAddon=load
    lua.execute("""
    SlashCmdList={};frames={}; loads=0
    NextStepAdvisorDB={levelMode=mode=='missing' and 'auto' or mode,raidLog={marker=1}}
    function noop() end
    print=noop
    function CreateFrame()
     local f={events={},RegisterEvent=function(self,k) self.events[k]=true end,
       SetScript=function(self,k,v) self[k]=v end,CreateTexture=CreateFrame,CreateFontString=CreateFrame,
       IsShown=function()return false end}
     setmetatable(f,{__index=function(t,k) if k:match('^Set') or k:match('^Enable') or k:match('^Register') or k=='Hide' or k=='Show' or k=='ClearAllPoints' then return noop end end})
     table.insert(frames,f);return f
    end
    function fire(k,...)for i=1,#frames do local f=frames[i];if f.events[k] and f.OnEvent then f:OnEvent(k,...) end end end
    function LoadAddOn(name)
     loads=loads+1
     if mode=='missing' then return nil,'MISSING' end
     return loadAddon(name)
    end
    function UnitXP()return 321 end
    function UnitXPMax()return 987 end
    C_QuestLog={GetNumQuestLogEntries=function()return 1 end,
      GetInfo=function(i)return {questID=88,title="TestQuest",level=25} end}
    function UnitLevel() return level end
    function UnitClass()return 'Mage','MAGE' end
    function GetInstanceInfo()return 'World','none',0 end
    function GetServerTime()return 1800000000 end
    function GetTime()return 1234 end
    function UnitGUID()return 'Player-1-AB' end
    function UnitName()return "Example" end
    GetZoneText=UnitName;GetSubZoneText=UnitName;GetRealmName=UnitName
    C_Timer={After=noop}; UIParent=CreateFrame();Minimap=CreateFrame()
    """)
    load('NextStepAdvisor')
    lua.execute("""
    fire('PLAYER_LOGIN');fire('PLAYER_ENTERING_WORLD');fire('PLAYER_REGEN_ENABLED')
    local l=NSA_Main.levelModule
    assert((l~=nil)==expected)
    assert(loads==((expected or mode=='missing') and 1 or 0))
    assert(NextStepAdvisorDB.raidLog.marker==1)
    if expected then
      assert(l.started and l.db~=NSA_Main.db and l.VERSION==NSA_Main.VERSION)
      assert(l.db.arrow==false and l.db.overlay.show==false)
      assert(l.Quests and l.Gear and l.DungeonPlan and l.Telemetry)
      SlashCmdList.NEXTSTEPADVISOR('stats')
      fire('QUEST_LOG_UPDATE')
      SlashCmdList.NEXTSTEPADVISOR('snapshot')
      assert(l.db.analysisSnapshot.quests[1].id==88 and l.db.analysisSnapshot.player.xp==321)
      SlashCmdList.NEXTSTEPADVISOR('save')
      assert(NSA_Main.db.analysisSnapshot.quests==nil)
      assert(l.db.analysisSnapshot.quests[1].id==88)
    else assert(not NextStepAdvisorDB.leveling) end
    SlashCmdList.NEXTSTEPADVISOR('level off')
    assert(NextStepAdvisorDB.levelMode=='off')
    SlashCmdList.NEXTSTEPADVISOR('level auto')
    assert(NextStepAdvisorDB.levelMode=='auto')
    """)
print('PASS dual mode: auto 25/59/60, forced on/off, optional folder absent')
