-- Synthetic aircraft samples for the embedded practice script and real map zones.
-- Exercise the timer, F10 controls and cockpit flags. No DCS flight or audio claims.
local source = ... or io.read('*a')
local now, tick, position, heading, speed, height = 0, nil, {x=0,z=0}, 0, 0, 0
local commands, flags, zones, errors = {}, {}, {}, {}
local text, sound = '', ''
local function noop() end
local player = {
    isExist=function() return true end,
    getName=function() return 'Clean' end,
    getAmmo=function() return {} end,
    inAir=function() return height > 0 end,
    getPosition=function()
        local a = math.rad(heading)
        return {p={x=position.x, y=1.6+height*.3048, z=position.z},
                x={x=math.cos(a), z=math.sin(a)}}
    end,
    getVelocity=function() return {x=0, y=0, z=speed*.514444} end,
}
local host = {
    math=math, coroutine=coroutine, string=string, table=table, next=next,
    ipairs=ipairs, pairs=pairs, pcall=pcall, type=type, tostring=tostring, error=error,
    env={info=function(s)
        if s:find('SCRIPT ERROR') or s:find('using an estimate') then errors[#errors+1]=s end
    end},
    world={getPlayer=function() return player end},
    land={getHeight=function() return 0 end},
    coord={LOtoLL=function(p) return p.x,p.z end, LLtoLO=function(a,b) return {x=a,z=b} end},
    timer={getTime=function() return now end, scheduleFunction=function(fn) tick=tick or fn end},
    trigger={
        misc={getZone=function(n) return zones[n] end, getUserFlag=function(n) return flags[n] or 0 end},
        action={outText=function(s) text=s end, outSound=function(n) sound=n end,
                setUserFlag=function(k,v) flags[k]=v end, smoke=noop, effectSmokeStop=noop},
        smokeColor={Green=0},
    },
    missionCommands={addCommand=function(n,_,fn) commands[n]=fn end, addSubMenu=noop},
}
local function run(src)
    if setfenv then setfenv(assert(loadstring(src)),host)()
    else assert(load(src,'@practice','t',host))() end
end
local first,last = source:find('\n-- END MISSION DATA\n',1,true)
assert(first)
run(source:sub(1,first-1))
host.env.mission = host.mission
for _,z in pairs(host.mission.triggers.zones) do
    zones[z.name]={point={x=z.x,z=z.y},radius=z.radius}
end
run(source:sub(last+1))
local function advance(n)
    for i=1,n do
        now = tick(nil,now)
        assert(not errors[1], errors[1])
    end
end
local function point(name) return zones[name].point end
local function fly(p,ft,hdg,kt)
    position,height,heading,speed = p,ft,hdg or 0,kt or 0
end
local function begin(name,pad)
    fly(point(pad),0)
    advance(24)
    commands[name]()
    advance(2)
    assert(text:find('Trimble NAV page 2'),text)
    flags['9171']=1
    advance(2)
    flags['9171']=0
    advance(6)
end
local function result(name)
    local score=host.LBP.results.Clean and host.LBP.results.Clean[name]
    assert(score and score.total==500 and score.medal=='PLATINUM',name..': '..text)
    commands['Exit exercise']()
    advance(1)
end
local function interpolate(a,b,t,side)
    local dx,dz=b.x-a.x,b.z-a.z
    local length=math.sqrt(dx*dx+dz*dz)
    return {x=a.x+t*dx-side*dz/length,z=a.z+t*dz+side*dx/length}
end
advance(10)
assert(text:find('voiceover by CallSimon'),text)
begin('Precision','PRECISION-START')
local a,b=point('PRECISION-START'),point('PRECISION-END')
local variation=({Nevada=11.8,Caucasus=6.5})[host.mission.theatre]
local target=tonumber(text:match('assigned heading, (%d+)'))+variation
fly(a,15,target)
advance(32)
for i=1,300 do fly(interpolate(a,b,i/300,0),15,target,8); advance(1) end
local function hover(feet,kt,ticks)
    local length=math.sqrt((a.x-b.x)^2+(a.z-b.z)^2)
    fly(interpolate(b,a,feet*.3048/length,0),15,target,kt)
    advance(ticks)
end
local function unfinished()
    assert(not (host.LBP.results.Clean and host.LBP.results.Clean.Precision),text)
end
-- The pad radius is 30 ft. Drifting outside the central 15 ft must reset the clock.
hover(14,0,35)
hover(24,0,30)
unfinished()
hover(14,0,35)
unfinished()
hover(14,3,1)
hover(14,0,48)
unfinished()
hover(14,0,6)
result('Precision')

begin('180 turn','180')
height=15
advance(28)
local direction=sound:find('right') and 1 or -1
for turn=1,2 do
    for i=1,60 do heading=heading+direction*3; advance(1) end
    advance(63)
    direction=-direction
end
result('180 turn')

begin('Bob','180')
height=15
advance(30)
for rep=1,2 do height=40; advance(27); height=15; advance(34) end
result('Bob')

begin('Slide','SLIDE-R')
local r,l=point('SLIDE-R'),point('SLIDE-L')
local nose=math.deg(math.atan2(l.z-r.z,l.x-r.x))+90
fly(r,20,nose)
advance(30)
for leg=1,2 do
    for i=1,75 do fly(interpolate(r,l,i/75,0),20,nose,31); advance(1) end
    speed=0
    advance(47)
    r,l=l,r
end
result('Slide')

for _,level in ipairs({'Easy','Hard'}) do
    local name='Slalom '..level
    local zone=level:sub(1,1)..'SLALOM'
    begin(name,zone)
    local first,last=point(zone),point(zone..'-FINISH')
    local steps=level=='Easy' and 480 or 530
    for i=0,steps+10 do
        local p=interpolate(first,last,i/steps,0)
        local offset=0
        for c=1,10 do
            local cone=point(zone..'-'..c)
            if (p.x-cone.x)^2+(p.z-cone.z)^2 < 40^2 then offset=(-1)^c*11 end
        end
        fly(interpolate(first,last,i/steps,offset),45,0,65)
        advance(1)
    end
    result(name)

    name='Circle '..level
    zone=level:sub(1,1)..'CIRCLE'
    begin(name,zone..'LAND')
    local center,radius=point(zone),zones[zone].radius
    fly({x=center.x+radius,z=center.z},50,180)
    advance(30)
    local dir=sound:find('left') and 1 or -1
    local kt=level=='Easy' and 20 or 15
    local count=math.floor(2*math.pi*radius/(kt*.514444*.1))
    for lap=1,2 do
        for i=1,count+1 do
            local angle=i*2*math.pi*dir/count
            fly({x=center.x+radius*math.cos(angle),z=center.z+radius*math.sin(angle)},
                50,180+math.deg(angle),kt)
            advance(1)
        end
        speed=0
        advance(38)
        dir=-dir
    end
    result(name)
end

-- A second attempt can be started through F10 and cancelled with the release button.
fly(point('180'),0)
advance(24)
commands['Bob']()
commands['Start (same as trigger)']()
advance(8)
assert(text:find('Lift to'),text)
flags['9170']=1
advance(28)
assert(not text:find('Exercise closed'),text)
advance(5)
assert(text:find('Exercise closed'),text)
