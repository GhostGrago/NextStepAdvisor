local _,ns=...
local f=CreateFrame("Frame")
local db, warned
local function say(s) print("|cff58ddbaNSA 复盘|r "..s) end
local function logging()
    if type(LoggingCombat)~="function" then return nil end
    local ok,v=pcall(LoggingCombat)
    if ok then return v==true or v==1 end
end
local function advanced()
    local get=(C_CVar and C_CVar.GetCVar) or GetCVar
    return get and tostring(get("advancedCombatLogging"))=="1"
end
-- One sample per second during selected encounters only. Never persist protected values.
local function public(fn,...)
    if type(fn)~="function" then return nil end
    local ok,x=pcall(fn,...)
    if not ok or (issecretvalue and issecretvalue(x)) then return nil end
    return x
end
local function bit(x)
    if x==true or x==1 then return 1 end
    if x==false or x==0 then return 0 end
end
-- Hostile and friendly probes use different denominators. No distance inference.
local profiles={
 HUNTER={75,2973}, MAGE={116,133}, WARLOCK={686,172},
 ROGUE={1752,53}, WARRIOR={78,772}, PRIEST={585,2061,true},
 SHAMAN={403,331,true}, PALADIN={20271,635,true}, DRUID={5176,774,true}
}
local function range(id)
    local name=public(C_Spell and C_Spell.GetSpellName,id) or public(GetSpellInfo,id)
    local v
    if name then v=bit(public(IsSpellInRange,name,"target")) end
    if v==nil then v=bit(public(C_Spell and C_Spell.IsSpellInRange,id,"target")) end
    return v
end
local function mark(p,key,v)
    if v==nil then return end
    p[key]=(p[key] or 0)+v
    p[key.."N"]=(p[key.."N"] or 0)+1
end
local function sample(v)
    local p=v.probe
    p.n=p.n+1
    local speed=public(GetUnitSpeed,"player")
    if type(speed)=="number" then mark(p,"move",speed>0 and 1 or 0) end
    local mana,cap=public(UnitPower,"player"),public(UnitPowerMax,"player")
    if type(mana)=="number" and type(cap)=="number" and cap>0 then mark(p,"low",mana*5<cap and 1 or 0) end
    local has=bit(public(UnitExists,"target"))
    mark(p,"target",has)
    if has~=1 then return end
    local def=profiles[p.class]
    if not def then return end
    local enemy=bit(public(UnitCanAttack,"player","target"))==1
    if enemy then
        mark(p,"shot",range(def[1]))
        if not def[3] then mark(p,"melee",range(def[2])) end
    elseif def[3] and bit(public(UnitCanAssist,"player","target"))==1 then
        mark(p,"melee",range(def[2]))
    end
end
local elapsed=0
local function tick(_,dt)
    elapsed=elapsed+dt
    if elapsed<1 then return end
    elapsed=0
    local v=db and db.open
    if not v or not v.probe or db.mode=="off" then f:SetScript("OnUpdate",nil);return end
    if not pcall(sample,v) then v.probe.errors=(v.probe.errors or 0)+1 end
end
local function finishProbe(v)
    local p=v.probe
    if not p then return end
    local guid=public(UnitGUID,"player")
    if type(guid)~="string" or not guid:match("^Player%-%d+%-%x+$") then return end
    local fields={"NSA80",p.class or "HUNTER",guid,v.id,v.start,v.finish,p.n,p.changes,p.errors or 0}
    for _,key in ipairs({"move","low","target","shot","melee"}) do
        fields[#fields+1]=p[key] or 0
        fields[#fields+1]=p[key.."N"] or 0
    end
    v.sampleLine=table.concat(fields,"|")
end
local function summary()
    for i=#db.history,1,-1 do
        local v=db.history[i]
        if v.probe then
            local p=v.probe
            local function fmt(k)
                if not p[k.."N"] then return "未知" end
                return math.floor(100*p[k]/p[k.."N"]+0.5).."%"
            end
            say(v.name.." · "..p.n.."次采样 · 移动 "..fmt("move").." · 主资源低于20% "..fmt("low").." · 有目标 "..fmt("target").." · 目标变更 "..p.changes)
            local pair=profiles[p.class or "HUNTER"]
            if pair then
                local function label(id) return public(C_Spell and C_Spell.GetSpellName,id) or public(GetSpellInfo,id) or ("#"..id) end
                say("射程内："..label(pair[1]).." "..fmt("shot").." · "..label(pair[2]).." "..fmt("melee"))
            end
            return
        end
    end
    say("还没有现场数据，请在下一场首领战后查看。")
end


local function sync()
    if not db then return end
    local zone,kind,_,_,_,_,_,id=GetInstanceInfo()
    local target=kind=="raid" or (kind=="party" and db.mode=="all")
    if db.open and kind and (not target or db.open.instance~=id) then
        db.open.status="interrupted"; db.open=nil
    end
    local active=logging()
    if not active then db.mine=nil end
    if target and db.mode~="off" then
        if active==false then
            local ok=pcall(LoggingCombat,true)
            if ok and logging() then db.mine=true; say("已开始录制："..(zone or kind)) end
        end
        if not warned then
            if not logging() then say("未检测到录制，请检查 /combatlog") end
            if not advanced() then say("请在设置中开启高级战斗日志，才能比较开战装备和天赋。") end
            warned=true
        end
    elseif db.mode=="off" or (kind and kind~="raid" and kind~="party") or kind=="party" then
        warned=nil
        if db.mine and active then
            pcall(LoggingCombat,false)
            if not logging() then db.mine=nil; say("已停止本插件启动的录制。") end
        end
    end
end
local function handle(_,event,id,name,diff,size,success)
    if event=="PLAYER_TARGET_CHANGED" then
        if db and db.mode~="off" and db.open and db.open.probe then db.open.probe.changes=db.open.probe.changes+1 end
        return
    elseif event=="PLAYER_LOGIN" then
        db=ns.db.combatReview or {mode="raid",history={}}
        ns.db.combatReview=db
        db.open=db.history[#db.history]
        if db.open and db.open.status~="started" then db.open=nil end
        sync()
        if db.open and db.open.probe then f:SetScript("OnUpdate",tick) end
    elseif db then
        if event=="ENCOUNTER_END" then
            for i=#db.history,1,-1 do
                local v=db.history[i]
                if v.id==id and v.status=="started" then
                    v.finish=GetServerTime()
                    v.status=(success==1 or success==true) and "kill" or "wipe"
                    finishProbe(v)
                    break
                end
            end
            if db.open and db.open.id==id then db.open=nil end
        elseif event=="ENCOUNTER_START" then
            sync()
            local zone,kind,_,_,_,_,_,instance=GetInstanceInfo()
            if kind~="raid" and kind~="party" then return end
            if db.open then db.open.status="interrupted" end
            local v={id=id,name=name,zone=zone,instance=instance,start=GetServerTime(),difficulty=diff,
                     size=size,status="started",logged=logging(),advanced=advanced()}
            db.history[#db.history+1]=v; db.open=v
            if db.mode=="all" or (db.mode=="raid" and kind=="raid") then
                local _,job=UnitClass("player")
                v.probe={n=0,changes=0,class=job or "UNKNOWN"}
                elapsed=0
                f:SetScript("OnUpdate",tick)
            end
            if #db.history>150 then table.remove(db.history,1) end
        else sync() end
    end
end
for _,e in ipairs({"PLAYER_TARGET_CHANGED","PLAYER_LOGIN","PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","ENCOUNTER_START","ENCOUNTER_END"}) do f:RegisterEvent(e) end
f:SetScript("OnEvent",handle)
SLASH_NSAREVIEW1="/nsar"
SlashCmdList.NSAREVIEW=function(msg)
    if not db then return end
    local m=msg:lower():match("^%s*(%S*)")
    if m=="stats" then summary();return end
    if m=="raid" or m=="all" or m=="off" then db.mode=m; sync() end
    say("模式 "..db.mode.." | 录制 "..(logging() and (db.mine and "NSA" or "外部") or "关").." | 高级 "..(advanced() and "开" or "关"))
    say("/nsar raid 仅团本 · all 含五人本 · off 停止自动接管 · list 最近记录 · stats 采样")
    if m=="list" then
        for i=#db.history,math.max(1,#db.history-4),-1 do
            local v=db.history[i]
            say(date("%m/%d %H:%M",v.start).." "..v.name.." "..v.status.." "..(v.finish and (v.finish-v.start).."秒" or ""))
        end
    end
end
