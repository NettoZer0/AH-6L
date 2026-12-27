-- DCS x is grid north, z is east. Mission route points call east "y".
local M={}
local function number(n)return type(n)=='number' and n==n and math.abs(n)<1e8 end
local function xyz(p)
    if type(p)~='table' then return end
    local x,y,z=p.x or p[1],p.y or p[2],p.z or p[3]
    if number(x) and number(y) and number(z) then return x,y,z end
end
local function ident(v,default)
    return type(v)=='string' and v:find('%a') and v:upper():sub(1,8) or default
end
local function channel(n)return number(n) and n>=1 and n<=126 and n%1==0 end
local function each(t)return pairs(type(t)=='table' and t or {}) end
local function explicitBand(b)
    local value=b.modeChannel or b.channelMode or b.band
    if type(value)=='string' then
        value=value:upper()
        if value=='X' or value=='Y' then return value end
    end
end

-- Only explicit, enabled route actions. A trigger is not evidence that a
-- transmitter has switched on. Never substitute a unit's initial coordinates.
function M.mission(data)
    local groups,units={},{}
    for _,side in each(data and data.coalition) do
        for _,country in each(side.country) do
            for _,kind in ipairs({'ship','vehicle','plane','helicopter'}) do
                for _,g in each(country[kind] and country[kind].group) do
                    if number(g.groupId) and not g.uncontrolled then
                        groups[#groups+1]=g
                        for slot,u in each(g.units) do
                            if number(u.unitId) and number(slot) then
                                units[u.unitId]={group=g.groupId,slot=slot,id=u.unitId}
                            end
                        end
                    end
                end
            end
        end
    end
    local tracks={}
    for _,g in ipairs(groups) do
        local points=g.route and g.route.points or {}
        local track={events={},cursor=1}
        for index,p in ipairs(points) do
            local task=p.task and p.task.params
            for _,item in ipairs(task and task.tasks or {}) do
                local action=item.params and item.params.action
                local a=action and action.params or {}
                local start=action and action.id=='ActivateBeacon'
                local stop=action and action.id=='DeactivateBeacon'
                local ch=tonumber(a.channel)
                local unit=units[a.unitId or a.unit_id] or (not (a.unitId or a.unit_id)
                    and g.units and g.units[1] and units[g.units[1].unitId])
                if item.enabled~=false and action and (stop or (start and unit and channel(ch)
                    and (not a.type or a.type==4 or a.type==5))) then
                    if start then track.hasBeacon=true end
                    track.events[#track.events+1]={start=start,unit=unit,band=explicitBand(a),channel=ch,
                        frequency=tonumber(a.frequency),air=a.AA==true,
                        ident=ident(a.callsign or a.callsignName,'TCN'),first=index==1,
                        x=p.x,z=p.y,time=index==1 and (tonumber(g.start_time) or 0) or nil}
                end
            end
        end
        if track.hasBeacon then tracks[#tracks+1]=track end
    end
    return tracks
end

function M.advance(tracks,now,lookup)
    for _,track in ipairs(tracks) do
        local function position(u)
            if u and lookup then return lookup(u.group,u.id,u.slot) end
        end
        -- Advance route actions when the emitting unit reaches their fix.
        -- Check later actions even while another channel is selected.
        local event=track.events[track.cursor]
        while event do
            local unit=event.unit or (track.active and track.active.unit)
            local bx,_,bz=xyz(position(unit))
            if not bx then break end
            if event.first then
                if now<event.time then break end
            elseif not number(event.x) or not number(event.z) or
                (event.x-bx)^2+(event.z-bz)^2>250^2 then break end
            track.active=event.start and event or nil
            track.cursor=track.cursor+1;event=track.events[track.cursor]
        end
    end
end

local function matches(tuning,ch,declared,hz,terrainType)
    if ch~=nil and tonumber(ch)~=tuning.channel then return false end
    local exact=hz and hz>0 and (hz==tuning.hz or (terrainType==5 and hz==tuning.paired))
    if ch==nil and not exact then return false end
    if declared then return declared==tuning.band end
    if hz and hz>0 then return exact end
    -- Several terrain files only supply a channel. Preserve their X default;
    -- a mission transmitter needs an explicit band or an exact frequency.
    return terrainType and tuning.band=='X'
end

function M.tacan(static,tracks,tuning,now,lookup,own,visible)
    M.advance(tracks,now,lookup)
    local x,y,z=xyz(own)
    if not x or not channel(tuning.channel) or (tuning.band~='X' and tuning.band~='Y') then return end
    local air=tuning.air==true
    local best
    local function consider(p,id,mobile)
        local bx,by,bz=xyz(p)
        if not bx then return end
        local dx,dz=bx-x,bz-z
        local distance=math.sqrt(dx*dx+(by-y)^2+dz*dz)
        if distance<370000 and (not best or distance<best.distance)
            and visible(x,y,z,bx,by+15,bz) then
            best={distance=distance,grid=math.atan2(dz,dx),ident=ident(id,'TCN'),mobile=mobile}
        end
    end
    for _,b in each(static) do
        if (b.type==4 or b.type==5) and (b.AA==true)==air and
            matches(tuning,b.channel,explicitBand(b),tonumber(b.frequency),b.type) then
            consider(b.position,b.callsign,false)
        end
    end
    for _,track in ipairs(tracks) do
        local a=track.active
        if a and a.air==air and lookup and matches(tuning,a.channel,a.band,a.frequency) then
            consider(lookup(a.unit.group,a.unit.id,a.unit.slot),a.ident,true)
        end
    end
    return best
end

function M.locChannel(hz)
    return type(hz)=='number' and hz>=108100000 and hz<=111950000
        and hz%50000==0 and math.floor(hz/100000)%2==1
end
function M.localizer(beacons,hz,own,visible)
    local x,y,z=xyz(own)
    if not x or not M.locChannel(hz) then return end
    local best
    for _,b in each(beacons) do
        if b.type==16640 and b.frequency==hz and number(b.direction) then
            local bx,by,bz=xyz(b.position)
            if bx then
                -- Terrain direction points out from the antenna toward approach.
                local course=math.rad(b.direction+180)
                local dx,dz=bx-x,bz-z
                local along=dx*math.cos(course)+dz*math.sin(course)
                local cross=dx*math.sin(course)-dz*math.cos(course)
                local angle=math.deg(math.atan2(cross,along))
                local range=math.sqrt(dx*dx+dz*dz)
                if along>0 and math.abs(angle)<=35 and range<=1852*(math.abs(angle)<=10 and 18 or 10)
                    and (not best or range<best.range) and visible(x,y,z,bx,by+5,bz) then
                    best={range=range,cross=cross/1852,angle=angle,grid=math.atan2(dz,dx),
                        ident=ident(b.callsign,'LOC')}
                end
            end
        end
    end
    return best
end
return M
