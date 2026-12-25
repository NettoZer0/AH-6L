-- Only link identical ordered mission plans. ARGUS sequences; the two HSDs
-- share one request stream. A direct-to, draft or stored point is never copied.
local M={}
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<1e8 end
function M.signature(route)
    if #route==0 or #route>128 then return 0 end
    local s=#route
    for _,p in ipairs(route) do
        if not finite(p.x) or not finite(p.z) then return 0 end
        for _,v in ipairs({p.x,p.z}) do s=(s*257+math.floor(v+.5))%16777213 end
        s=(s*3+(p.breakBefore and 2 or 1))%16777213
    end
    return s+1
end
function M.origin(s)
    local o=s.resetOrigin
    if o and o.dest==s.route[s.active] then return o end
    s.resetOrigin=nil
end
function M.argus(s,own,get,set,now)
    local signature=own.valid and finite(now) and M.signature(s.route) or 0
    local seq=get('NAV_REQ_SEQ')
    if seq~=s.requestSeen then
        s.requestSeen=seq
        local i=get('NAV_REQ_LEG')
        local stamp=get('NAV_REQ_TIME')
        if signature~=0 and get('NAV_REQ_PLAN')==signature and s.route[i] and
            finite(stamp) and now>=stamp and now-stamp<.5 then
            if i~=s.active then s:waypoint(i-s.active) end
            s.autoSequence=get('NAV_REQ_AUTO')==1
        end
    end
    if s.resetRequested then
        s.resetRequested=nil
        if own.valid and s.source=='GPS' and s.route[s.active] then
            s.resetOrigin={x=own.x,z=own.z,lat=own.lat,lon=own.lon,dest=s.route[s.active]}
            s:resetSequence('RES P.P.');s.sequenceHoldUntil=s.now+5
            s.message='RES P.P. / WPT '..s.active;s.menu=false
        else s.message='RES P.P. NEEDS GPS LEG' end
        s.messageUntil=s.now+3
    end
    s:updateSequence(own,now)
    local o=M.origin(s)
    set('NAV_GPS_PLAN',signature);set('NAV_GPS_LEG',s.active)
    set('NAV_GPS_AUTO',s.autoSequence and 1 or 0)
    set('NAV_GPS_RESET',o and 1 or 0)
    set('NAV_GPS_X',o and o.x or 0);set('NAV_GPS_Z',o and o.z or 0)
    set('NAV_GPS_ACK',seq);set('NAV_GPS_TIME',now or -1)
end
function M.hsd(s,get,set,now)
    local stamp=get('NAV_GPS_TIME')
    local function disconnect()
        s.link=nil;s.resetOrigin=nil
        return false
    end
    if s.direct or not finite(now) or not finite(stamp) or now-stamp>.35 or now<stamp or
        not s.activePlanIndex or get('NAV_GPS_PLAN')==0 then return disconnect() end
    if s.linkRevision~=s.planRevision then
        local plan={}
        for i,row in ipairs(s.flightPlan) do
            local p=s:findId(row.id)
            if not p or p.kind~='MISSION' then return disconnect() end
            plan[i]={x=p.x,z=p.z,breakBefore=row.breakBefore}
        end
        s.linkSignature=M.signature(plan);s.linkRevision=s.planRevision;s.link=nil
    end
    local i=get('NAV_GPS_LEG')
    if get('NAV_GPS_PLAN')~=s.linkSignature or not s.flightPlan[i] then return disconnect() end
    local last=s.link
    if last and (last.i~=s.activePlanIndex or last.auto~=s.auto) then
        local seq=(get('NAV_REQ_SEQ')+1)%1000000
        set('NAV_REQ_PLAN',s.linkSignature);set('NAV_REQ_LEG',s.activePlanIndex)
        set('NAV_REQ_AUTO',s.auto and 1 or 0);set('NAV_REQ_TIME',now);set('NAV_REQ_SEQ',seq)
        s.link={i=s.activePlanIndex,auto=s.auto,pending=seq,time=now}
        s.resetOrigin=nil
        return true
    end
    if last and last.pending and get('NAV_GPS_ACK')~=last.pending and now-last.time<.5 then return true end
    if i~=s.activePlanIndex then
        local _,index=s:findId(s.flightPlan[i].id)
        s:manualSelect(index);s.activePlanIndex=i
    end
    s.auto=get('NAV_GPS_AUTO')==1
    s.link={i=i,auto=s.auto}
    s.resetOrigin=nil
    local x,z=get('NAV_GPS_X'),get('NAV_GPS_Z')
    if get('NAV_GPS_RESET')==1 and finite(x) and finite(z) then s.resetOrigin={x=x,z=z,index=i} end
    s.previous=nil
    return true
end
return M
