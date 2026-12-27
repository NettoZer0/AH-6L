-- Run production navigation code with deterministic terrain, radio and clock inputs.
local dir=(AH6L_TEST_ROOT or './')..'Cockpit/Scripts/'
local B=dofile(dir..'Radios/BeaconNavigation.lua')
local function yes()return true end
local function no()return false end
local function near(a,b)assert(math.abs(a-b)<1e-6,tostring(a)..' != '..tostring(b))end
local function waypoint(action,x)
    return {x=x,y=0,task={params={tasks={{enabled=true,params={action=action}}}}}}
end
local group={groupId=8,units={{unitId=42}},start_time=12,route={points={
    waypoint({id='ActivateBeacon',params={type=4,channel=13,modeChannel='Y',callsign='USS',unitId=42}},0),
    waypoint({id='DeactivateBeacon'},9000)}}}
local tracks=B.mission({coalition={blue={country={{ship={group={group}}}}}}})
assert(#tracks==1)
local north=4000
local function lookup(g,id,slot)
    assert(g==8 and id==42 and slot==1)
    if north then return {x=north,y=100,z=0} end
end
local function receive(time,band,visibility)
    return B.tacan({},tracks,{channel=13,band=band},time,lookup,{0,100,0},visibility or yes)
end
assert(not receive(11,'Y') and not receive(12,'X'))
near(receive(12,'Y').distance,4000);north=3000;near(receive(13,'Y').distance,3000)
assert(not receive(14,'Y',no));north=nil;assert(not receive(15,'Y'))
north=9000;assert(not receive(16,'Y'));north=2000;assert(not receive(17,'Y'))
local stations={{type=4,channel=13,frequency=974e6,position={5000,0,0},callsign='FAR'},
    {type=5,channel=13,frequency=974e6,position={0,0,1000},callsign='NEAR'}}
assert(B.tacan(stations,{},{channel=13,band='X',hz=974e6},1,nil,{0,0,0},yes).ident=='NEAR')
assert(not B.tacan(stations,{},{channel=13,band='Y',hz=1100e6},1,nil,{0,0,0},yes))
-- Simultaneous transmitters on the same channel, including a closer ground
-- station. A live position alone never establishes a mode or band.
local function transmitter(id,fields)
    fields.unitId=id;fields.channel=13
    return {groupId=id,units={{unitId=id}},route={points={
        waypoint({id='ActivateBeacon',params=fields},0)}}}
end
local mixed=B.mission({coalition={blue={country={{plane={group={
    transmitter(1,{AA=true,callsign='UNKNOWN'}),
    transmitter(2,{AA=true,band='y',callsign='AIRY'}),
    transmitter(3,{AA=true,frequency=974e6,callsign='AIRX'}),
    transmitter(4,{AA=false,channelMode='Y',callsign='GNDY'}),
    transmitter(5,{modeChannel='x',frequency=1100e6,callsign='GNDX'}),
}}}}}}})
local function tune(band,air,terrain)
    local tuning={channel=13,band=band,hz=band=='X' and 974e6 or 1100e6,air=air}
    return B.tacan(terrain or {},mixed,tuning,0,
        function(g,id,slot)assert(g==id and slot==1);return {id*1000,0,0} end,
        {0,0,0},yes)
end
assert(tune('X',false).ident=='GNDX' and tune('Y',false).ident=='GNDY')
assert(tune('X',true,stations).ident=='AIRX' and tune('Y',true,stations).ident=='AIRY')
assert(tune('X',false,stations).ident=='NEAR')
local fixed={{type=4,channel=13,position={100,0,0},callsign='FIX'}}
assert(tune('X',false,fixed).ident=='FIX' and tune('Y',false,fixed).ident=='GNDY')
fixed[1].modeChannel='y'
assert(tune('X',false,fixed).ident=='GNDX' and tune('Y',false,fixed).ident=='FIX')
fixed[1].channel=12;fixed[1].frequency=1100e6
assert(tune('Y',false,fixed).ident=='GNDY')
local vortac={{type=5,channel=96,frequency=114900000,position={100,0,0}}}
local x96={channel=96,band='X',hz=1183e6,paired=114900000}
local y96={channel=96,band='Y',hz=1057e6,paired=114950000}
assert(B.tacan(vortac,{},x96,0,nil,{0,0,0},yes))
assert(not B.tacan(vortac,{},y96,0,nil,{0,0,0},yes))
vortac[1].channel=nil
assert(B.tacan(vortac,{},x96,0,nil,{0,0,0},yes))
assert(not B.tacan(vortac,{},y96,0,nil,{0,0,0},yes))
local ils={{type=16640,frequency=110300000,direction=180,position={10000,0,0},callsign='LOC'}}
local function loc(x,z,vis)return B.localizer(ils,110300000,{x,100,z},vis or yes)end
assert(B.locChannel(108100000) and B.locChannel(111950000) and not B.locChannel(110200000))
near(loc(0,0).angle,0);near(loc(0,1852).cross,1);near(loc(0,-1852).cross,-1)
assert(not loc(11000,0) and not loc(0,0,no) and not loc(-30000,0) and not loc(0,8000))
local Link=dofile(dir..'Modern/route_link.lua')
local N=dofile(dir..'ARGUS7000/core/NavigationMath.lua')
local raw={{x=0,y=0},{x=1000,y=0},{x=1000,y=500}}
local gps=dofile(dir..'ARGUS7000/core/ArgusNavigation.lua').new(N,dofile(dir..'ARGUS7000/core/NavigationData.lua').route(raw))
local hsd=dofile(dir..'Modern/flight_plan.lua').attach(dofile(dir..'Modern/navigation.lua').new())
hsd:load(raw)
local p={}
local function get(k)return p[k] or 0 end
local function set(k,v)p[k]=v end
local own={x=200,z=250,valid=true,speed=0}
local function cycle(t)
    Link.argus(gps,own,get,set,t)
    return Link.hsd(hsd,get,set,t)
end
assert(cycle(1));hsd:stepPlan(1);assert(cycle(2) and cycle(2.1) and gps.active==3)
gps:waypoint(-1);assert(cycle(3) and hsd.selected==2)
gps.menu=true;gps:tap('SEL');assert(cycle(4) and not gps.menu)
near(hsd:previousPlanPoint().z,250);near(gps:guidance(own).cross,0)
assert(hsd.selected==2 and gps.active==2)
gps:waypoint(1);assert(cycle(5) and not hsd.resetOrigin)
hsd:directTo(1);assert(not cycle(6) and gps.active==3)
hsd:resume();assert(cycle(7));gps.route[1].x=50;assert(not cycle(8))
gps.route[1].x=0;assert(cycle(9));assert(not Link.hsd(hsd,get,set,10))
local charts=dofile(dir..'Modern/charts.lua')
local a=charts.tile('64maa00_x7_z0.tif.dds','64m')
local b=charts.tile('64mxab00_x0_z0.tif.dds','64m')
near(a.north,32768);near(b.north,-32768);near(a.east,b.east)
assert(not charts.tile('32maa00_x0_z0.tif.dds','64m'))
print('PASS: mission TACAN, localizer, plan link, RES P.P. and chart indexing')
