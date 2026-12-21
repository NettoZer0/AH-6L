-- Run the production engine sounder with mocked host/source lifetimes.
local path=(AH6L_TEST_ROOT or "./").."Sounds/Sounders/"
local api={ContextWorld="world",ContextCockpit="cabin",ContextHeadphones="headphones",ContextCockpit2D="2d"}
local env=setmetatable({ED_AudioAPI=api},{__index=_G})
env.dofile=function(name) return setfenv(assert(loadfile(path..name)),env)() end
function api.createHost(context) return context end
function api.destroyHost() end
function api.setHostPosition() end
function api.setHostOrientation() end
function api.setHostVelocity() end
function api.setHostTimestamp() end
local created,played={},{}
function api.createSource(host,name)
    -- DCS supplies its own pilot breathing effects.
    if name:match("^AH6L_") then created[name]=true end
    return {host=host,name=name,playing=false,starts=0}
end
function api.setSourceGain(s,g)
    assert(not s.destroyed and g>=0 and g<100)
    if s.host=="cabin" then assert(g<3,s.name.." excessive cabin gain: "..g) end
    s.gain=g
end
function api.setSourcePitch(s,p) assert(not s.destroyed and p>=.05 and p<10);s.pitch=p end
function api.isSourcePlaying(s) return s.playing end
function api.playSourceLooped(s)
    assert(not s.destroyed)
    if created[s.name] then played[s.name]=true end
    s.playing=true
    s.starts=s.starts+1
end
function api.playSourceOnce(s) assert(s.host=="cabin");api.playSourceLooped(s) end
function api.stopSource(s) assert(not s.destroyed);s.playing=false end
function api.destroySource(s) assert(not s.playing);s.destroyed=true end
env.dofile("Aircraft/Planes/AH-6L.lua")
local e=env.AH6L.engines[1]
local world=e.exterior
local function checkLegacy(start,running)
    assert(world.start.playing==start,"Unexpected legacy startup sound")
    for _,key in ipairs({"engine_l","engine_r","turbine_l","turbine_r"}) do
        assert(world[key].playing==running,"Unexpected legacy engine layer: "..key)
    end
end
local function tick(n,flags,nr)
    env.onUpdate({coreRPM_1=n,fanRPM_1=nr or .6,thrust_1=(7*1048576+flags*16384+127+64*128)/8388608,vTrue=0})
    if env.AH6L.cockpit.initialized then checkLegacy(false,false) end
end
tick(0,0)
assert(not next(e.cockpit))
tick(.2,25)
checkLegacy(true,false)
env.onEvent_cockpitCreate()
checkLegacy(false,false)
local s=e.cockpit
local function checkEngineGain(source,base)
    assert(math.abs(source.gain/base-2.81838293)<1e-7,source.name.." needs +9 dB")
end
tick(0,0)
assert(world.thump.playing and world.whistle.playing,"Keep world rotor layers in the cabin")
assert(e.exterior.cyclic_buffet.gain==5 and math.abs(e.exterior.regime_buffet.gain-5.1*(64/127)^2)<1e-6)
tick(0,7)
assert(s.Contactor==nil,"The switch controller owns the contactor; never double the BATT click")
assert(s.Inverter.playing and s.Pump.playing)
assert(s.Inverter.gain==.19 and s.Pump.gain==.32)
assert(world.thump.gain==1.5*math.sqrt(.6) and world.whistle.gain==.1*math.sqrt(.6))
tick(.0005,7)
assert(not s.CoreWhine.playing,"Group gain must not change the onset threshold")
tick(.03,9)
assert(s.StarterRelay.starts==1 and s.StarterMotor.playing and not s.Igniter.playing)
checkEngineGain(s.StarterRelay,.7)
checkEngineGain(s.StarterMotor,.91)
local pitch=s.StarterMotor.pitch
tick(.12,25)
-- CoreWhine has twice the original PCM amplitude.
assert(s.CoreSweep.playing and s.CoreSweep.pitch==.12/.32 and s.CoreSweep.gain==2*s.CoreWhine.gain)
tick(.16,25)
assert(math.abs(s.CoreSweep.gain/(2*s.CoreWhine.gain)-.5)<1e-6)
assert(not s.Pump.playing and not s.Inverter.playing)
for i=1,3000 do tick(.16-.000001*i,25) end
assert(s.StarterMotor.pitch>pitch and s.StarterMotor.starts==1 and s.Igniter.starts==1)
checkEngineGain(s.Igniter,.24)
assert(s.LightOff.starts==0 and not s.Burn.playing)
assert(s.GasFlow.starts==0 and s.DriveWhine.starts==0 and s.Turbine.starts==0,"No powered sound in dry crank")
assert(s.Accessory.starts==0 and s.GearMesh.starts==0)
tick(.15,1)
assert(not s.CoreSweep.playing,"No upper sweep on coast-down")
checkEngineGain(s.StarterRelay,.42)
assert(not s.StarterMotor.playing and s.CoreWhine.playing and not s.Igniter.playing)
tick(.14,25)
assert(s.StarterMotor.starts==2 and s.StarterRelay.starts==3)
tick(.14,57,0)
checkEngineGain(s.LightOff,.8)
checkEngineGain(s.Burn,.57+.43*.14/.4)
assert(s.GasFlow.playing and not s.DriveWhine.playing and not s.Turbine.playing)
local flow,core=s.GasFlow.gain,s.CoreWhine.gain
for _,n in ipairs({.2,.3,.4,.5,.58}) do
    tick(n,57,.2)
    assert(not s.CoreSweep.playing and s.CoreWhine.playing,"Only the lower core band should persist")
    assert(s.GasFlow.gain>flow and s.CoreWhine.gain>core)
    if n==.2 or n==.58 then
        local spool=(n-.12)/.52
        local coreDb=n==.2 and 9 or 15
        local flowGain=n==.2 and 10^(9/20) or 2.94
        assert(math.abs(2*s.CoreWhine.gain-(.7+.29*spool)*10^(coreDb/20))<1e-6)
        assert(math.abs(s.GasFlow.gain-.9*spool^.8*flowGain)<1e-6)
    end
    flow,core=s.GasFlow.gain,s.CoreWhine.gain
end
tick(.58,33,.2)
assert(s.GasFlow.gain==flow and s.CoreWhine.gain==core,"No fade on starter release")
assert(s.LightOff.starts==1 and s.Burn.playing and not s.StarterMotor.playing)
local drive,whine=s.DriveWhine.gain,s.Turbine.gain
local lastPitch=s.CoreWhine.pitch
for _,nr in ipairs({.35,.52,.75,.98}) do
    tick(.64,33,nr)
    assert(s.DriveWhine.playing and s.DriveWhine.pitch==nr and s.DriveWhine.gain>drive)
    assert(s.Turbine.playing and s.Turbine.starts==1 and s.Turbine.gain>whine)
    assert(s.GearMesh.playing and s.GearMesh.pitch==nr and s.Accessory.pitch==1)
    assert(math.abs(s.Turbine.pitch-(.34+.66*nr))<1e-6)
    whine=s.Turbine.gain
    assert(s.GasFlow.gain>flow and s.GasFlow.starts==1 and s.DriveWhine.starts==1)
    drive=s.DriveWhine.gain
end
for _,n in ipairs({.64,.76,.94,1,1.2}) do
    tick(n,33,1.1)
    assert(math.abs(2*s.CoreWhine.gain-.99*10^(15/20))<1e-6)
    checkEngineGain(s.Burn,1)
    checkEngineGain(s.DriveWhine,1)
    assert(s.Turbine.gain==2.94 and s.GearMesh.gain==2.94)
    local expectedFlow=.9+.1*math.min(1,(n-.64)/.24)
    assert(s.GasFlow.gain>=flow and math.abs(s.GasFlow.gain-expectedFlow*2.94)<1e-6)
    flow=s.GasFlow.gain
    assert(s.Burn.playing and s.CoreWhine.playing and s.Burn.starts==1 and s.CoreWhine.starts==1)
    assert(s.CoreWhine.pitch>lastPitch and s.CoreWhine.pitch<2)
    lastPitch=s.CoreWhine.pitch
end
tick(.64,33,.78)
assert(s.LightOff.starts==1 and s.StarterMotor.starts==2)
local runningCore,runPitch,runGain=s.CoreWhine.gain,s.Turbine.pitch,s.Turbine.gain
local runDrive,runFlow=s.DriveWhine.gain,s.GasFlow.gain
local mesh,acc=s.GearMesh.gain,s.Accessory.gain
tick(.64,1,.78)
assert(not s.Burn.playing and s.CoreWhine.gain==runningCore)
assert(s.Turbine.playing and s.Turbine.pitch==runPitch and s.Turbine.gain==runGain)
assert(s.GasFlow.playing and s.GasFlow.gain<runFlow and s.DriveWhine.playing and s.DriveWhine.gain<runDrive)
assert(s.Turbine.starts==1 and s.GasFlow.starts==1 and s.DriveWhine.starts==1)
assert(s.GearMesh.gain==mesh and s.Accessory.gain==acc)
assert(s.GearMesh.starts==1 and s.Accessory.starts==1)
tick(.38,1,.73)
assert(s.Accessory.pitch<.55 and s.GearMesh.pitch>.64 and s.GearMesh.pitch<.73)
assert(s.GearMesh.gain<mesh and not s.StarterMotor.playing)
local coastPitch,coastGain=s.Turbine.pitch,s.Turbine.gain
-- In the FM rundown from idle, N1 falls to 38% while the free turbine
-- retains about 78% of its cutoff speed. Nr decays more slowly.
assert(math.abs(coastPitch/runPitch-.78)<.03 and coastGain<runGain and s.DriveWhine.pitch==.73)
for i=1,200 do tick(.38,0,.73) end
assert(s.Turbine.pitch==coastPitch and s.Turbine.gain==coastGain,"No DC or update-rate dependence")
tick(.3,0,.70)
assert(not s.Burn.playing and s.CoreWhine.playing,"Core coasts after fuel cutoff")
assert(s.Turbine.pitch<coastPitch and s.Turbine.gain<coastGain)
tick(.16,0,.56)
assert(math.abs(s.GearMesh.pitch/.78-.64)<.025,"Lower harmonics should retain about 64% of cutoff pitch")
tick(.1,0,.5)
assert(s.Turbine.playing and not s.GasFlow.playing and s.DriveWhine.playing)
tick(.07,0,.5)
assert(not s.Turbine.playing and s.CoreWhine.playing)
tick(0,0,.5)
assert(not s.CoreWhine.playing and not s.Turbine.playing,"Rotor alone cannot sustain engine noise")
assert(not s.Accessory.playing and not s.GearMesh.playing and s.DriveWhine.playing)
tick(0,0,.08)
assert(not s.DriveWhine.playing and not e.coast)
tick(.2,25)
assert(not s.GasFlow.playing and not s.DriveWhine.playing)
tick(.22,57)
assert(s.LightOff.starts==2)
tick(.21,25)
assert(not s.Turbine.playing and not s.GasFlow.playing,"Dry motoring cancels tail after abort")
e:update(.2,.6,0,0/0,0,0)
checkLegacy(false,false)
for _,source in pairs(s) do assert(not source.playing) end
tick(.22,57)
assert(s.LightOff.starts==2,"No repeated catch after a dropout")
e:DBGstop()
tick(.23,57)
assert(s.LightOff.starts==2)
local old=s.StarterMotor
env.onEvent_cockpitDestroy()
assert(old.destroyed and not next(s))
tick(.24,57)
checkLegacy(false,false) -- no replay on droop after running
tick(.8,35)
checkLegacy(false,true)
env.onEvent_cockpitCreate()
checkLegacy(false,false)
tick(.8,35)
assert(s.LightOff.starts==0 and s.Inverter.playing)
assert(s.CoreWhine.playing and s.Burn.playing and not s.StarterMotor.playing and not s.CoreSweep.playing)
assert(s.GasFlow.playing and s.DriveWhine.playing and s.Turbine.playing)
e:update(.8,.6,0,(5*1048576+1023)/8388608,0,0)
checkLegacy(false,false)
assert(e.exterior.cyclic_buffet.gain==5 and not s.Inverter.playing)
tick(0,0)
tick(.12,25)
assert(s.CoreWhine.pitch==.12/.32 and s.StarterMotor.playing)
env.onEvent_cockpitDestroy()
tick(.13,25)
checkLegacy(true,false)
-- Exercise the forward-flight layers as well as the parked engine cycle.
e:update(.8,1,0,0,0,65)
assert(world.wash.playing and world.slap.playing)
for name in pairs(created) do assert(played[name],"Unused sound source: "..name) end
local manifest=assert(io.open((AH6L_TEST_ROOT or "./").."Build/runtime.json","r"))
local files=manifest:read("*a")
manifest:close()
-- The aircraft mute, switch and warning are owned outside the sounder.
local other={AH6L_NONE=true,AH6L_Contactor=true,AH6L_EngineWarning=true}
for name in files:gmatch('"Sounds/sdef/([^"]+)%.sdef"') do
    assert(played[name] or other[name],"Unplayed sound definition: "..name)
    played[name]=nil
end
assert(not next(played),"Missing sound definition: "..tostring(next(played)))
print("PASS: audio carrier, dry cranking, retry, release, catch, hot entry and source cleanup")
print("PASS: cockpit isolation, sustained idle and run-up, exterior engine restoration")
print("PASS: rising gas flow and powered drive, continuous release, unchanged accessories and rotor")
print("PASS: fuel cutoff, falling turbine pitch, electrical shutdown and rotor freewheel")
