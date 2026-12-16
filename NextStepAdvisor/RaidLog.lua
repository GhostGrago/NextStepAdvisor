-- CN Forever: Thursday 07:00 CST. Only server-confirmed snapshots are stored.
local _, ns = ...
local frame = CreateFrame("Frame")
local week, anchor = 604800, 1796857200
local function boundary(t) return t - (t-anchor)%week + week end
local function flag(v) return v==true or v==1 end
local function read()
    local now = GetServerTime()
    local count = GetNumSavedInstances()
    if not count or not now or now<anchor then return end
    local snap = {checkedAt=now, weekEnds=boundary(now), raids={}}
    for i=1,count do
        local name,id,secs,diff,locked,extended,_,raid,_,label,total,done = GetSavedInstanceInfo(i)
        if not name or raid==nil then return end
        if flag(raid) and (flag(locked) or flag(extended)) then
            if not secs or secs<=0 then return end
            local r={name=name,id=tostring(id),difficulty=diff,label=label,resetAt=now+secs,
                     total=total,done=done,bosses={}}
            if GetSavedInstanceEncounterInfo then
                for j=1,total or 0 do
                    local ok,b,_,k=pcall(GetSavedInstanceEncounterInfo,i,j)
                    if ok and b and k~=nil then
                        table.insert(r.bosses,{name=b,killed=flag(k)})
                    end
                end
            end
            table.insert(snap.raids,r)
        end
    end
    return snap
end
local pending, serial=false,0
local function show(s)
    print("团本CD · "..date("%m-%d %H:%M",s.checkedAt).."（本机时间）")
    if #s.raids==0 then print("服务器未返回已锁定的团本。") end
    for _,r in ipairs(s.raids) do
        print(r.name.."  "..(r.done or "?").."/"..(r.total or "?").."  重置 "..date("%m-%d %H:%M",r.resetAt))
        local left={}
        for _,b in ipairs(r.bosses) do
            if not b.killed then table.insert(left,b.name) end
        end
        if #left>0 then print("未击杀："..table.concat(left,"、")) end
    end
end
local function update()
    if not ns.db then return end
    local ok,s=pcall(read)
    if not ok or not s then return end
    local db=ns.db.raidLog or {weeks={}}
    local key=tostring(s.weekEnds)
    local old=db.weeks[key]
    -- Never replace a still-active lock with an incomplete response.
    if old then
        for _,a in ipairs(old.raids) do
            local found=false
            for _,b in ipairs(s.raids) do
                if a.name==b.name and a.difficulty==b.difficulty then
                    if (b.done or 0)<(a.done or 0) then return end
                    found=true
                end
            end
            if not found and a.resetAt>s.checkedAt then return end
        end
    end
    db.weeks[key]=s
    db.latest=key
    for k in pairs(db.weeks) do
        if tonumber(k)<=s.weekEnds-8*week then db.weeks[k]=nil end
    end
    ns.db.raidLog=db
    if pending then pending=false; show(s) end
end
local function request()
    if RequestRaidInfo then pcall(RequestRaidInfo) end
end
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("UPDATE_INSTANCE_INFO")
frame:RegisterEvent("ENCOUNTER_END")
frame:SetScript("OnEvent",function(_,event,_,_,_,_,success)
    if event=="UPDATE_INSTANCE_INFO" then update()
    elseif event=="PLAYER_ENTERING_WORLD" or success==1 then
        C_Timer.After(2,request)
        C_Timer.After(10,request)
    end
end)
SLASH_NSARAIDLOG1="/nsacd"
SlashCmdList.NSARAIDLOG=function()
    pending=true
    serial=serial+1
    local token=serial
    request()
    C_Timer.After(5,function()
        if pending and token==serial then
            pending=false
            print("团本CD：尚未同步，保留旧记录。请稍后重试或输入 /raidinfo。")
        end
    end)
end
