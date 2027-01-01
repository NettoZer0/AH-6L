-- Run the production engine sounder with mocked host/source lifetimes.
local path=(AH6L_TEST_ROOT or "./").."Sounds/Sounders/"
local api={ContextWorld="world",ContextCockpit="cabin",ContextHeadphones="headphones",ContextCockpit2D="2d"}
local env=setmetatable({ED_AudioAPI=api},{__index=_G})
env.dofile=function(name) return setfenv(assert(loadfile(path..name)),env)() end
local engineHosts=0
function api.createHost(context,name)
    if name=="AH6LEngine" then
        assert(context=="cabin" and engineHosts==0)
        engineHosts=1
        return "engine"
    end
    return context
end
function api.destroyHost(host)
    if host=="engine" then assert(engineHosts==1);engineHosts=0 end
end
function api.setHostPosition(host,x,y,z)
    if host=="engine" then assert(x==-.617 and y==-.12116 and z==0) end
end
function api.setHostOrientation() end
function api.setHostVelocity() end
function api.setHostTimestamp() end
local created,played,live={},{},{}
function api.createSource(host,name)
    -- DCS supplies its own pilot breathing effects.
    local source={host=host,name=name,playing=false,starts=0}
    if name:match("^AH6L_") then
        assert(host and not live[host..name],"Missing host or duplicate source: "..name)
        live[host..name]=source
        created[name]=true
    end
    return source
end
function api.setSourceGain(s,g)
    assert(not s.destroyed and g>=0 and g<=2.95,s.name.." invalid gain: "..tostring(g))
    s.gain=g
end
function api.setSourcePitch(s,p) assert(not s.destroyed and p>=.05 and p<10);s.pitch=p end
function api.isSourcePlaying(s) return s.playing end
function api.playSourceLooped(s)
    assert(not s.destroyed)
    if s.name=="AH6L_OpenRotor" or s.name=="AH6L_RotorFrame" then
        local other=s.name=="AH6L_OpenRotor" and "AH6L_RotorFrame" or "AH6L_OpenRotor"
        assert(not live["2d"..other].playing,"Overlapping cabin blade beats")
    end
    if created[s.name] then played[s.name]=true end
    s.playing=true
    s.starts=s.starts+1
end
function api.playSourceOnce(s)
    if s.name=="AH6L_LightOff" or s.name=="AH6L_FarLightOff" then
        assert(s.host=="world" or s.host=="engine")
    else
        assert(s.host=="cabin")
    end
    api.playSourceLooped(s)
end
function api.stopSource(s) assert(not s.destroyed);s.playing=false end
function api.destroySource(s) assert(not s.playing and not s.destroyed);s.destroyed=true;live[s.host..s.name]=nil end
env.dofile("Aircraft/Planes/AH-6L.lua")
local e=env.AH6L.engines[1]
local world=e.exterior
local air=e.airborne
local seatTrim=10^(-5/20)
local worldTrim=10^(-6/20)
local cabinTrim=worldTrim*seatTrim
local bassTrim=10^(-7/20) -- keep the low layer's +4 dB reference before the -9 dB cut
local turbineTrim=10^(-14/20)
local function checkDistant()
    local count=0
    for key,far in pairs(e.distant) do
        local near=world[key]
        assert(far.host=="world" and far.name==near.name:gsub("AH6L_","AH6L_Far"))
        assert(far.playing==near.playing and far.starts==near.starts and far.pitch==near.pitch)
        if near.playing then
            local cap=2.95*worldTrim
            local direct=near.gain/seatTrim
            local beat=key=="thump" or key=="slap" or key=="BuffetHub" or key=="BuffetSlap"
            local expected=math.min(cap,1.2*direct)*(beat and 1.85 or 1)+(direct-near.gain)/1.8
            assert(math.abs(far.gain-math.min(2.95,expected))<1e-7,key)
        end
        count=count+1
    end
    assert(count==7 and not e.distant.disc)
    for _,name in ipairs({"CoreWhine","Burn","Flame","Turbine","CoreSweep","StarterMotor"}) do
        local near,far=air[name],air["Far"..name]
        assert(far.host=="world" and far.playing==near.playing,name)
        if far.playing then
            assert(far.pitch==near.pitch and math.abs((near.gain+far.gain)*seatTrim-near.gain)<1e-7)
        end
    end
end
for _,key in ipairs({"CoreWhine","CoreSweep","StarterMotor","Burn","LightOff","Flame","Turbine",
                     "CoreWhineScatter","BurnScatter","TurbineScatter"}) do
    assert(air[key].host=="world" and air[key].name=="AH6L_"..key)
end
assert(air.Exhaust.host=="world" and air.Exhaust.name=="AH6L_Exhaust")
assert(not created.AH6L_EngineTV3117L and not created.AH6L_EngineTV3117Start)
local function tick(n,flags,nr,fitted)
    local tag=fitted and 6 or 7
    env.onUpdate({coreRPM_1=n,fanRPM_1=nr or .6,thrust_1=(tag*1048576+flags*16384+127+64*128)/8388608,vTrue=0})
    checkDistant()
    assert(air.Exhaust.playing==(flags>=32 and n>=.4446),"Unexpected exhaust")
    assert(not created.AH6L_ReignTicks,"Only the cockpit switch controller plays the igniter")
    assert(world.disc.host=="world" and world.disc.playing==world.thump.playing)
    assert(world.disc.starts==world.thump.starts and world.disc.pitch==world.thump.pitch)
    assert(world.slap.starts==world.thump.starts and world.slap.pitch==world.thump.pitch)
    assert(world.tail.host=="world")
    if nr==0 then assert(not world.tail.playing)
    elseif (nr or .6)>=.08 then assert(world.tail.playing) end
    if world.tail.playing then assert(world.tail.pitch==world.thump.pitch) end
    assert(not air.FlameScatter and not e.cabinEngine.FlameScatter)
    if e.inCockpit then assert(e.cabinEngine.Flame) end
    if air.Flame.playing then assert(math.abs(air.Flame.pitch-(.97+.12*n))<1e-7) end
    for _,key in ipairs({"CoreWhine","Burn","Turbine"}) do
        local a,b=air[key],air[key.."Scatter"]
        if e.inCockpit then
            assert(e.cabinEngine[key],"Missing direct cabin sound: "..key)
            local reflected=key=="CoreWhine" or key=="Turbine"
            assert((e.cabinEngine[key.."Scatter"]~=nil)==reflected,key)
        end
        assert(a.playing==b.playing and a.starts==b.starts and a.pitch==b.pitch)
        if a.playing then assert(math.abs(b.gain/a.gain-.83*.96/(.91*.93))<1e-7) end
    end
    for name,c in pairs(e.cabinEngine) do
        local w=air[name]
        assert(c.host=="engine")
        if name~="LightOff" then assert(c.playing==(fitted==true and w.playing)) end
        if c.playing then
            local ratio=name:find("Scatter") and .91/.96 or .86/.93
            if name=="StarterMotor" or name=="CoreSweep" then ratio=.72 end
            if name=="LightOff" then ratio=.82 end
            assert(fitted and w.playing)
            assert(c.pitch==w.pitch and math.abs(c.gain/w.gain-ratio)<1e-7)
        end
    end
end
-- Replay inputs from the sound host, before any local FM packets. DCS can
-- supply a running core and zero fan speed for another player's helicopter.
local function remote(core,fan,power,speed)
    env.onUpdate({coreRPM_1=core,fanRPM_1=fan,turbPower_1=power,thrust_1=power,vTrue=speed})
    assert(not e.hasEngineState and not e.engineFlags and not e.tailStopped)
    assert(not e.cyclicActive and not e.regimeActive and not next(e.cockpit))
    assert(not air.StarterMotor.playing and not air.LightOff.playing)
    checkDistant()
end
remote(.77,0,.272,0)
assert(world.thump.playing and world.tail.playing and world.disc.playing and world.whistle.playing)
assert(world.thump.pitch==1 and world.tail.pitch==1 and air.Turbine.pitch==1)
assert(air.CoreWhine.playing and air.Burn.playing and air.Flame.playing and air.Exhaust.playing)
local remoteStarts=world.thump.starts
local remoteMix={}
for _,bank in ipairs({world,e.distant,air}) do
    for _,v in pairs(bank) do
        if v.playing then remoteMix[v]={v.gain,v.pitch} end
    end
end
-- AI can cross the buffet, fitted-door and open-door tag ranges. Its
-- positive rotor feed takes precedence even when lower than the estimate.
for _,p in ipairs({.625,.749,.75,.751,.875,.998}) do
    remote(.92,.921,p,24)
    assert(world.thump.starts==remoteStarts and world.thump.pitch==.921 and world.tail.playing)
    assert(world.wash.playing and air.Exhaust.playing and air.Burn.playing)
end
remote(.6,nil,0,0)
assert(world.thump.pitch>.49 and world.thump.pitch<.51)
remote(.2,0,0,0)
assert(not world.thump.playing and not world.tail.playing and not air.Turbine.playing)
remote(0,0,0,0)
for _,v in pairs(air) do assert(not v.playing) end
remote(0,.8,0,0)
assert(world.thump.playing and world.thump.pitch==.8 and not air.Exhaust.playing)
env.onEvent_cockpitCreate()
env.onUpdate({coreRPM_1=.77,fanRPM_1=0,thrust_1=0})
assert(not world.thump.playing and not air.Exhaust.playing)
env.onEvent_cockpitDestroy()
-- Before the first engine packet, the same exterior loops follow RPM.
-- Uncertain switch states cannot start a relay, starter or light-off.
local function untagged(n,carrier)
    e:update(n,.6,0,carrier,0,0)
    assert(not air.StarterMotor.playing and air.LightOff.starts==0)
end
untagged(0)
untagged(.2)
assert(air.CoreWhine.playing and not air.Burn.playing and not air.Exhaust.playing)
untagged(.53,0)
local partial=air.Burn.gain
untagged(.8,(5*1048576+1023)/8388608)
assert(air.Burn.playing and air.Burn.gain>partial and air.Turbine.playing and air.Exhaust.playing and air.Flame.playing)
assert(not e.engineFlags and not e.hasEngineState)
for _,invalid in ipairs({-1,0/0,math.huge,"missing"}) do
    untagged(invalid)
    assert(not air.CoreWhine.playing and not air.Exhaust.playing)
end
untagged(.8)
env.onEvent_cockpitCreate()
untagged(.8)
for _,source in pairs(air) do assert(not source.playing) end
env.onEvent_cockpitDestroy()
untagged(.8)
local handoff=air.Exhaust.starts
tick(.8,35)
assert(air.Exhaust.starts==handoff and air.LightOff.starts==0,"Seamless handoff to FM")
-- Same steady state with a real local FM packet and no load accents.
env.onEvent_cockpitCreate()
e:update(.77,1,0,(7*1048576+35*16384+.5)/8388608,0,0)
for _,bank in ipairs({world,e.distant,air}) do
    for _,v in pairs(bank) do
        local mix=remoteMix[v]
        assert(v.playing==(mix~=nil),v.name.." remote playback mismatch")
        if mix then assert(v.gain==mix[1] and v.pitch==mix[2],v.name.." remote mix mismatch") end
    end
end
env.onEvent_cockpitDestroy()
e:update(.77,0,0,(7*1048576+35*16384+.5)/8388608,0,0)
assert(not world.thump.playing,"Tagged rotor stop must survive cockpit removal")
e:update(.77,0,0,0,0,0)
assert(not world.thump.playing,"Lost local telemetry must not invent rotation")
tick(0,0)
assert(not next(e.cockpit))
untagged(.8)
for _,source in pairs(air) do assert(not source.playing) end
local priorFlow,priorTurbine,priorBurn=air.Flame.starts,air.Turbine.starts,air.Burn.starts
tick(.2,25)
assert(air.StarterMotor.playing and air.CoreWhine.playing)
local starterStarts=air.StarterMotor.starts
env.onEvent_cockpitCreate()
local s=e.cockpit
assert(s.GearMesh.host=="2d")
local function checkBuffet(gain,fitted)
    local function live(v) return v.playing and v.gain or 0 end
    local function check(source,clock,shared,target)
        assert(source.playing==clock.playing and source.starts==clock.starts)
        if not clock.playing then return end
        assert(source.pitch==clock.pitch)
        if target==0 then assert(source.gain==0) end
        local added=(shared+source.gain)^2-shared^2
        local trim=cabinTrim
        target=target*trim
        assert(math.abs(added-target^2)<1e-6 or (math.abs(source.gain-2.95*trim)<1e-7 and added<target^2))
    end
    local hub=.5734*1.65*live(world.thump)+.4266*1.2*live(world.slap)
    for _,name in ipairs({"BuffetHub","BuffetSlap"}) do
        local w=world[name]
        assert(w.host=="world" and w.name=="AH6L_"..name)
        check(w,world.thump,hub,1.1901*gain)
    end
    if not world.thump.playing or not e.engineFlags then
        for _,k in ipairs({"RotorFrame","ClosedImpact","OpenRotor","OpenImpact","OpenUpper","OpenBass"}) do
            assert(not s[k].playing,k)
        end
        return
    end
    local beat=fitted and s.RotorFrame or s.OpenRotor
    assert(s.RotorFrame.playing~=s.OpenRotor.playing)
    assert(beat.playing and beat.pitch==world.thump.pitch and beat.gain>0)
    -- Undo the render split and check the original frame, disc and load
    -- curves separately. Handoffs must keep the whole set running.
    local hit=fitted and s.ClosedImpact or s.OpenImpact
    assert(hit.playing and hit.pitch==beat.pitch and hit.starts==beat.starts)
    assert(s.ClosedImpact.playing==s.RotorFrame.playing and s.OpenImpact.playing==s.OpenRotor.playing)
    assert(s.OpenUpper.playing==s.OpenRotor.playing)
    local rise=math.max(0,math.min(1,(beat.pitch-.35)/.61))
    local level=math.max(.001,rise^2*(3-2*rise))
    local dry=beat.gain/(2*cabinTrim)
    assert(math.abs(dry-level)<1e-7)
    local frame=dry*(fitted and 2.72 or 2.65)
    local added=(hit.gain-beat.gain)/(2*cabinTrim)
    if fitted then
        assert(not s.OpenBass.playing)
        local shared=.1292*frame
        local expected=math.sqrt(shared^2+(1.1972*.38*gain)^2)-shared
        assert(math.abs(.60*added-expected)<1e-7,"Fitted buffet level")
        return
    end
    assert(s.OpenBass.playing and s.OpenBass.pitch==beat.pitch)
    assert(s.OpenUpper.pitch==beat.pitch and s.OpenUpper.starts==beat.starts)
    local bass=s.OpenBass.gain/(.78*frame*bassTrim)
    assert(math.abs(20*math.log10(bass)+9)<1e-6,"Rumble trim")
    local base=level*2.864806*(1-.20*(gain/2.95)^2)
    local impact=base*world.slap.gain*1.2/(world.thump.gain*1.65)
    local shared=.1292*frame+.5764*base+.4236*impact
    local accent=math.min(2.95,math.sqrt(shared^2+(1.1972*gain)^2)-shared)
    assert(math.abs(added+.001*2.864806*level-impact-accent)<1e-6,"Load and buffet")
    assert(math.abs(s.OpenUpper.gain*2.864806/(2*cabinTrim)-base-accent)<1e-6,"Disc and buffet")
end
local openLayers={"OpenRotor","OpenImpact","OpenUpper","OpenBass","OpenWash","OpenTail"}
assert(s.RotorFrame.host=="2d" and s.ClosedImpact.host=="2d")
for _,key in ipairs(openLayers) do assert(s[key].host=="2d") end
for _,key in ipairs({"DriveWhine","Accessory","Pump","Inverter","StarterRelay"}) do
    assert(s[key].host=="cabin")
end
tick(.2,25)
assert(air.StarterMotor.starts==starterStarts and s.StarterRelay.starts==0)
local function checkEngineGain(source,base)
    local trim=source.host=="world" and .96 or 1
    if source==air.LightOff then trim=trim*seatTrim
    elseif source~=s.StarterRelay then trim=trim*cabinTrim end
    assert(math.abs(source.gain/base-2.81838293*trim)<1e-7,source.name.." unexpected gain")
end
tick(0,0)
assert(world.thump.playing and world.whistle.playing,"Keep world rotor layers in the cabin")
checkBuffet(2.95,false)
tick(0,7)
assert(s.Contactor==nil,"The switch controller owns the contactor; never double the BATT click")
assert(s.Inverter.playing and s.Pump.playing)
assert(s.Inverter.gain==.19 and s.Pump.gain==.32)
local direct=.91*.93
assert(math.abs(world.thump.gain*.89-math.sqrt(.6)*1.5*.91*.93*cabinTrim)<1e-7)
assert(world.whistle.gain==math.sqrt(.6)*.1*.91*cabinTrim)
assert(math.abs(world.disc.gain*.89-math.sqrt(.6)*1.5*.91*.85*cabinTrim)<1e-7)
-- Count the next attempt separately from the exterior motoring test.
local relayStarts=s.StarterRelay.starts
local coreStarts=air.CoreWhine.starts
tick(.0005,7)
assert(not air.CoreWhine.playing,"Group gain must not change the onset threshold")
tick(.03,9)
assert(s.StarterRelay.starts==relayStarts+1 and air.StarterMotor.playing)
checkEngineGain(s.StarterRelay,.7)
checkEngineGain(air.StarterMotor,.91)
local pitch=air.StarterMotor.pitch
tick(.12,25)
-- CoreWhine has twice the original PCM amplitude.
assert(air.CoreSweep.playing and air.CoreSweep.pitch==.12/.32 and math.abs(air.CoreSweep.gain*direct-2*air.CoreWhine.gain)<1e-7)
tick(.16,25)
assert(math.abs(air.CoreSweep.gain*direct/(2*air.CoreWhine.gain)-.5)<1e-6)
assert(not s.Pump.playing and not s.Inverter.playing)
for i=1,3000 do tick(.16-.000001*i,25) end
assert(air.StarterMotor.pitch>pitch and air.StarterMotor.starts==starterStarts+1)
assert(air.LightOff.starts==0 and not air.Burn.playing)
assert(air.Flame.starts==priorFlow and s.DriveWhine.starts==0 and air.Turbine.starts==priorTurbine,"No powered sound in dry crank")
assert(s.Accessory.starts==0 and s.GearMesh.starts==0)
tick(.15,1)
assert(not air.CoreSweep.playing,"No upper sweep on coast-down")
checkEngineGain(s.StarterRelay,.42)
assert(not air.StarterMotor.playing and air.CoreWhine.playing)
tick(.14,25)
assert(air.StarterMotor.starts==starterStarts+2 and s.StarterRelay.starts==relayStarts+3)
tick(.14,57,0)
assert(air.StarterMotor.playing,"Starter continues through light-off")
checkEngineGain(air.LightOff,.8)
assert(air.FarLightOff.playing and math.abs(air.LightOff.gain+air.FarLightOff.gain-.8*10^(9/20)*.96)<1e-7)
checkEngineGain(air.Burn,(.57+.43*.14/.4)*direct)
assert(air.Flame.playing and not s.DriveWhine.playing and not air.Turbine.playing)
local flow,core=air.Flame.gain,air.CoreWhine.gain
assert(flow<.02,"Keep the light-off attack clear")
for _,n in ipairs({.2,.25,.3,.4,.5,.58}) do
    tick(n,57,.2)
    assert(not air.CoreSweep.playing and air.CoreWhine.playing,"Only the lower core band should persist")
    assert(air.Flame.gain>flow and air.CoreWhine.gain>core)
    if n==.25 then assert(air.Flame.pitch==1 and air.Flame.gain>.40,"Sustain the middle of light-off at its original pitch") end
    if n==.2 or n==.58 then
        local spool=(n-.12)/.52
        local coreDb=n==.2 and 9 or 15
        local flowGain=n==.2 and 10^(9/20) or 2.94
        assert(math.abs(2*air.CoreWhine.gain-(.7+.29*spool)*10^(coreDb/20)*.96*direct*cabinTrim)<1e-6)
        local sustained=n==.2 and .63*2/27 or .63
        assert(math.abs(air.Flame.gain-(sustained+.19*spool^.8)*flowGain*.89*direct*cabinTrim)<1e-6)
    end
    flow,core=air.Flame.gain,air.CoreWhine.gain
end
tick(.58,33,.2)
assert(air.Flame.gain==flow and air.CoreWhine.gain==core,"No fade on starter release")
assert(air.LightOff.starts==1 and air.Burn.playing and not air.StarterMotor.playing)
local drive,whine=s.DriveWhine.gain,air.Turbine.gain
local lastPitch=air.CoreWhine.pitch
for _,nr in ipairs({.35,.52,.75,.98}) do
    tick(.64,33,nr)
    assert(s.DriveWhine.playing and s.DriveWhine.pitch==nr and s.DriveWhine.gain>drive)
    assert(air.Turbine.playing and air.Turbine.starts==priorTurbine+1 and air.Turbine.gain>whine)
    assert(s.GearMesh.playing and s.GearMesh.pitch==nr and s.Accessory.pitch==1)
    assert(math.abs(air.Turbine.pitch-(.34+.66*nr))<1e-6)
    whine=air.Turbine.gain
    assert(air.Flame.gain>flow and air.Flame.starts==priorFlow+1 and s.DriveWhine.starts==1)
    drive=s.DriveWhine.gain
end
for _,n in ipairs({.64,.76,.94,1,1.2}) do
    tick(n,33,1.1)
    assert(math.abs(2*air.CoreWhine.gain-.99*10^(15/20)*.96*direct*cabinTrim)<1e-6)
    checkEngineGain(air.Burn,direct)
    checkEngineGain(s.DriveWhine,.50)
    checkEngineGain(s.Accessory,.36*.50)
    assert(math.abs(air.Turbine.gain-2.94*.96*direct*turbineTrim)<1e-7 and math.abs(s.GearMesh.gain-2.94*.18*cabinTrim)<1e-7)
    local expectedFlow=.82+.18*math.min(1,(n-.64)/.36)
    assert(air.Flame.gain>=flow and math.abs(air.Flame.gain-expectedFlow*2.94*.89*direct*cabinTrim)<1e-6)
    flow=air.Flame.gain
    assert(air.Burn.playing and air.CoreWhine.playing and air.Burn.starts==priorBurn+1 and air.CoreWhine.starts==coreStarts+1)
    assert(air.CoreWhine.pitch>lastPitch and air.CoreWhine.pitch<2)
    lastPitch=air.CoreWhine.pitch
end
tick(.64,33,.78)
assert(air.LightOff.starts==1 and air.StarterMotor.starts==starterStarts+2)
local runningCore,runPitch,runGain=air.CoreWhine.gain,air.Turbine.pitch,air.Turbine.gain
local runDrive,runFlow=s.DriveWhine.gain,air.Flame.gain
local mesh,acc=s.GearMesh.gain,s.Accessory.gain
tick(.64,1,.78)
assert(not air.Burn.playing and air.CoreWhine.gain==runningCore)
assert(air.Turbine.playing and air.Turbine.pitch==runPitch and air.Turbine.gain==runGain)
assert(air.Flame.playing and air.Flame.gain<runFlow and s.DriveWhine.playing and s.DriveWhine.gain<runDrive)
assert(air.Turbine.starts==priorTurbine+1 and air.Flame.starts==priorFlow+1 and s.DriveWhine.starts==1)
assert(s.GearMesh.gain==mesh and s.Accessory.gain==acc)
assert(s.GearMesh.starts==1 and s.Accessory.starts==1)
tick(.38,1,.73)
assert(s.Accessory.pitch<.55 and s.GearMesh.pitch>.64 and s.GearMesh.pitch<.73)
assert(s.GearMesh.gain<mesh and not air.StarterMotor.playing)
local coastPitch,coastGain=air.Turbine.pitch,air.Turbine.gain
-- In the FM rundown from idle, N1 falls to 38% while the free turbine
-- retains about 78% of its cutoff speed. Nr decays more slowly.
assert(math.abs(coastPitch/runPitch-.78)<.03 and coastGain<runGain and s.DriveWhine.pitch==.73)
for i=1,200 do tick(.38,0,.73) end
assert(air.Turbine.pitch==coastPitch and air.Turbine.gain==coastGain,"No DC or update-rate dependence")
local oldMesh=s.GearMesh
env.onEvent_cockpitDestroy()
assert(oldMesh.destroyed and not next(s))
tick(.38,0,.73)
assert(air.Turbine.playing and air.Turbine.starts==priorTurbine+1 and air.Turbine.pitch==coastPitch)
assert(air.Turbine.gain==coastGain)
env.onEvent_cockpitCreate()
tick(.38,0,.73)
assert(s.GearMesh.playing and s.DriveWhine.playing and air.Turbine.gain==coastGain)
tick(.3,0,.70)
assert(not air.Burn.playing and air.CoreWhine.playing,"Core coasts after fuel cutoff")
assert(air.Turbine.pitch<coastPitch and air.Turbine.gain<coastGain)
tick(.16,0,.56)
assert(math.abs(s.GearMesh.pitch/.78-.64)<.025,"Lower harmonics should retain about 64% of cutoff pitch")
tick(.1,0,.5)
assert(air.Turbine.playing and not air.Flame.playing and s.DriveWhine.playing)
tick(.07,0,.5)
assert(not air.Turbine.playing and air.CoreWhine.playing)
tick(0,0,.5)
assert(not air.CoreWhine.playing and not air.Turbine.playing,"Rotor alone cannot sustain engine noise")
assert(not s.Accessory.playing and not s.GearMesh.playing and s.DriveWhine.playing)
assert(not s.RotorFrame.playing and s.OpenRotor.playing and s.OpenTail.playing)
tick(0,0,.08)
assert(not s.DriveWhine.playing and not e.coast)
assert(not s.RotorFrame.playing and not s.OpenTail.playing)
assert(s.OpenRotor.playing and s.OpenRotor.gain<.003)
tick(0,0,0)
assert(not s.RotorFrame.playing)
for _,key in ipairs(openLayers) do assert(not s[key].playing) end
tick(.2,25)
assert(not air.Flame.playing and not s.DriveWhine.playing)
tick(.22,57)
assert(air.LightOff.starts==2)
tick(.21,25)
assert(not air.Turbine.playing and not air.Flame.playing,"Dry motoring cancels tail after abort")
e:update(.2,.6,0,0/0,0,0)
for _,source in pairs(s) do assert(not source.playing) end
for _,source in pairs(air) do assert(not source.playing) end
tick(.22,57)
assert(air.LightOff.starts==2,"No repeated catch after a dropout")
e:DBGstop()
for _,source in pairs(air) do assert(not source.playing) end
tick(.23,57)
assert(air.LightOff.starts==2)
local old=s.StarterRelay
local burnStarts=air.Burn.starts
env.onEvent_cockpitDestroy()
assert(old.destroyed and not next(s))
tick(.24,57)
assert(air.Burn.playing and air.Burn.starts==burnStarts and air.StarterMotor.playing)
tick(.8,35)
assert(air.Turbine.playing and not air.StarterMotor.playing)
env.onEvent_cockpitCreate()
tick(.8,35)
assert(air.LightOff.starts==2 and s.Inverter.playing and s.StarterRelay.starts==0)
assert(air.CoreWhine.playing and air.Burn.playing and air.Burn.starts==burnStarts)
assert(not air.StarterMotor.playing and not air.CoreSweep.playing)
assert(air.Flame.playing and s.DriveWhine.playing and air.Turbine.playing)
e:update(.8,.6,0,(5*1048576+1023)/8388608,0,0)
checkBuffet(2.95,nil)
assert(not s.Inverter.playing)
tick(0,0)
tick(.12,25)
assert(air.CoreWhine.pitch==.12/.32 and air.StarterMotor.playing)
env.onEvent_cockpitDestroy()
tick(.13,25)
tick(.15,57)
assert(air.LightOff.starts==3 and air.Burn.playing,"Exterior light-off")
env.onEvent_cockpitCreate()
tick(.15,57)
assert(air.LightOff.starts==3 and s.StarterRelay.starts==0,"No replay on entry")
env.onEvent_cockpitDestroy()
-- Exercise the forward-flight layers as well as the parked engine cycle.
e:update(.8,1,0,0,0,65)
for _,source in pairs(air) do assert(not source.playing) end
assert(world.wash.playing and world.slap.playing)
-- Recover directly into a running exterior view, then enter the cockpit.
local catches=air.LightOff.starts
tick(.8,35,1)
assert(air.Burn.playing and air.Turbine.playing and air.LightOff.starts==catches)
local turbineStarts=air.Turbine.starts
local exteriorGains={}
for _,bank in ipairs({world,e.distant,air})do
    for _,source in pairs(bank)do
        if source.playing then exteriorGains[source]={source.gain,source.pitch,source.starts} end
    end
end
local exhaustStarts=air.Exhaust.starts
local function checkCabinGains()
    assert(air.Exhaust.playing and air.Exhaust.starts==exhaustStarts and not e.cabinEngine.Exhaust)
    for source,prior in pairs(exteriorGains)do
        assert(source.playing and source.gain==prior[1] and source.pitch==prior[2] and
               source.starts==prior[3],source.name.." changed with cockpit ownership")
    end
end
env.onEvent_cockpitCreate()
tick(.8,35,1)
checkCabinGains()
assert(air.Turbine.starts==turbineStarts and air.LightOff.starts==catches)
assert(s.StarterRelay.starts==0 and s.GearMesh.playing)
local blades=world.thump.starts
tick(.8,35,1,true)
checkCabinGains()
assert(e.cabinEngine.Turbine.playing and e.cabinEngine.CoreWhine.playing)
assert(e.cabinEngine.TurbineScatter.playing and e.cabinEngine.CoreWhineScatter.playing)
assert(not e.cabinEngine.StarterMotor.playing and e.cabinEngine.LightOff.starts==0 and not e.cabinEngine.CoreSweep.playing)
checkBuffet(2.95,true)
tick(.8,35,1,false)
tick(.8,35,1,true)
assert(air.Turbine.starts==turbineStarts and world.thump.starts==blades and air.LightOff.starts==catches)
e:update(.8,1,0,0/0,0,0)
for _,c in pairs(e.cabinEngine) do assert(not c.playing) end
tick(.8,35,1,true)
tick(.7,1,.95,true)
assert(e.cabinEngine.Turbine.playing and not e.cabinEngine.Burn.playing)
local cabinTurbine=e.cabinEngine.Turbine
env.onEvent_cockpitDestroy()
assert(engineHosts==0 and cabinTurbine.destroyed and not next(e.cabinEngine))
assert(air.Turbine.playing and world.thump.starts==blades)
tick(.6,1,.9,true)
env.onEvent_cockpitCreate()
tick(.5,1,.85,true)
assert(e.cabinEngine.Turbine.playing and air.LightOff.starts==catches)
e:DBGstop()
for _,c in pairs(e.cabinEngine) do assert(not c.playing) end
assert(not world.disc.playing and not world.thump.playing and not world.tail.playing and not world.slap.playing)
-- Fitted-door cranking shares the same start and abort edges as the world.
tick(.12,25,0,true)
local cabin=e.cabinEngine
assert(cabin.StarterMotor.playing and cabin.CoreSweep.playing and not cabin.LightOff.playing)
tick(.14,57,0,true)
assert(cabin.LightOff.playing and cabin.LightOff.starts==1 and air.LightOff.starts==catches+1)
assert(not s.RotorFrame.playing)
tick(.15,25,0,true)
assert(not cabin.LightOff.playing and not air.LightOff.playing and not air.FarLightOff.playing)
assert(cabin.StarterMotor.playing,"Keep motoring after a failed catch")
tick(.16,57,0,true)
assert(cabin.LightOff.starts==2 and air.LightOff.starts==catches+2)
tick(.17,57,0,false)
assert(air.LightOff.playing and not cabin.LightOff.playing)
tick(.18,57,0,true)
assert(cabin.LightOff.starts==2 and not cabin.LightOff.playing and air.LightOff.starts==catches+2)
tick(.58,33,.3,true)
assert(not cabin.StarterMotor.playing and not cabin.CoreSweep.playing)
-- Rotor-aware packets have the last float32 bit set. Keep both earlier
-- door tags and the legacy buffet-only path covered above.
-- Exercise the nearest representable levels on both sides of the
-- buffet start and stop thresholds, with the blade field at maximum.
local function buffetStep(cyclic,regime,gain,nr)
    local packet=(7*1048576+35*16384+14*1024+regime*32+cyclic+.5)/8388608
    e:update(.78,nr or 1,0,packet,0,0)
    checkBuffet(gain,false)
end
buffetStep(0,0,0)
local openMain,openTail=s.OpenImpact.gain,s.OpenTail.gain
-- Original seat balance relative to the world hub.
local hubScale=world.thump.gain/(1.5*.91*.93/.89)
local baseAir=math.sqrt(10^(14/10)-1)*1.05
assert(math.abs(s.OpenUpper.gain-2*hubScale)<1e-7)
assert(math.abs(openTail-baseAir*.67*1.45*.9/(1.5*.93*1.65*.77)*.78*cabinTrim)<1e-6)
buffetStep(3,3,0)
buffetStep(4,0,5*(4/31)^2)
buffetStep(3,0,5*(3/31)^2)
buffetStep(2,3,0) -- the other input did not cross its start threshold
buffetStep(0,4,5.1*(4/31)^2)
buffetStep(0,3,5.1*(3/31)^2)
buffetStep(3,2,0)
buffetStep(31,0,2.95)
local eventStarts,localEventStarts=world.BuffetHub.starts,s.OpenRotor.starts
assert(s.OpenImpact.gain>openMain)
assert(s.OpenTail.gain==openTail and not s.RotorFrame.playing)
buffetStep(31,31,2.95)
buffetStep(0,31,2.95)
buffetStep(8,15,5.1*(15/31)^2)
assert(world.BuffetHub.starts==eventStarts and s.OpenRotor.starts==localEventStarts)
buffetStep(0,0,0)
assert(s.OpenImpact.gain==openMain)
-- A dropped layer must rejoin at the same loop origin as the other attacks.
local bassStarts=s.OpenBass.starts
s.OpenImpact.playing=false
buffetStep(0,0,0)
assert(s.OpenRotor.starts==localEventStarts+1 and world.BuffetHub.starts==eventStarts)
assert(s.OpenBass.starts==bassStarts,"Independent rumble must continue through attack recovery")
-- Pickup, loaded turns, abrupt cyclic, sustained descent and recovery
-- must modulate the same continuously audible source for each door fit.
for _,tag in ipairs({7,6}) do
    local beat=tag==7 and s.OpenImpact or s.ClosedImpact
    local starts
    for _,cue in ipairs({1,32}) do
        local quiet
        for _,level in ipairs({0,4,16,24,31,31,18,3,0}) do
            local previous
            for blade=0,14 do
                local packet=tag*1048576+35*16384+blade*1024+level*cue+.5
                e:update(.90,1.04,0,packet/8388608,0,18)
                checkBuffet(math.min(2.95,(cue==1 and 5 or 5.1)*(level/31)^2),tag==6)
                starts=starts or beat.starts
                assert(beat.starts==starts)
                if previous and tag==7 then assert(beat.gain>previous) end
                previous=beat.gain
            end
            quiet=quiet or beat.gain
            if level==0 then assert(beat.gain==quiet) else assert(beat.gain>quiet) end
        end
    end
end
buffetStep(31,0,2.95,.82)
buffetStep(31,0,2.95,.50)
buffetStep(31,31,0,.09)
buffetStep(0,31,2.95,1.44)
e:DBGstop()
checkBuffet(0,false)
buffetStep(3,3,0)
local function rotorPacket(tag,blade,speed,nr)
    local packet=(tag*1048576+35*16384+blade*1024+16*32+6+.5)/8388608
    e:update(.78,nr or 1,0,packet,0,speed)
    checkDistant()
    assert(e.engineFlags==35 and e.reinforced==(tag==6))
    local gain=5.1*(16/31)^2
    checkBuffet(gain,tag==6)
    if tag==6 then
        for _,key in ipairs(openLayers) do assert(not s[key].playing,key) end
    else
        assert(s.OpenTail.playing==world.tail.playing and s.OpenWash.playing==world.wash.playing)
        if blade<15 then
            local fraction=math.max(.001,blade/14)
            assert(math.abs(world.slap.gain*1.2/(world.thump.gain*1.65)-fraction)<1e-7)
        end
    end
end
rotorPacket(7,0,0)
local starts=world.slap.starts
local localStarts=s.OpenRotor.starts
assert(world.slap.playing and world.slap.gain<.005 and not world.wash.playing)
local parkedTail=world.tail.gain
rotorPacket(7,10,0)
assert(world.slap.gain>cabinTrim and world.wash.playing and world.wash.gain<.4*cabinTrim)
assert(world.tail.gain<parkedTail and world.tail.pitch==1)
rotorPacket(7,0,55)
assert(world.slap.gain<.4*cabinTrim and world.wash.gain>2*cabinTrim)
rotorPacket(7,14,55,1.44)
assert(math.abs(s.OpenWash.gain-baseAir*2.7/(1.5*.93*1.65*3.5)*cabinTrim)<1e-6)
assert(world.slap.gain*1.2<3 and world.wash.gain<3)
assert(world.thump.gain*1.65<3 and world.disc.gain*1.6978181728<3)
assert(s.OpenRotor.starts==localStarts and s.OpenImpact.gain>openMain)
assert(world.tail.pitch==1.44 and world.slap.starts==starts)
rotorPacket(7,15,30)
assert(not world.tail.playing and world.thump.playing)
e:update(.78,1,0,nil,0,30)
checkBuffet(0,false)
assert(not world.tail.playing,"Missing packet cannot repair a tail")
for _,key in ipairs(openLayers) do assert(not s[key].playing) end
assert(not s.RotorFrame.playing)
rotorPacket(7,0,30)
assert(world.tail.playing)
rotorPacket(6,5,0/0)
assert(world.wash.playing and world.slap.gain<1)
local still=world.slap.gain
rotorPacket(7,5,0)
assert(world.slap.gain==still,"Invalid speed must not synthesize forward flight")
-- Door fit can change cabin voices only, even with slap and wash active.
for _,speed in ipairs({0,12,15,20,21,45,55,60,65}) do
    rotorPacket(7,8,speed)
    assert(world.slap.playing and world.wash.playing and world.slap.starts==starts)
    local before={}
    for _,bank in ipairs({world,air}) do
        for _,v in pairs(bank) do
            before[v]={playing=v.playing,starts=v.starts,gain=v.gain,pitch=v.pitch}
        end
    end
    local frameStarts=s.RotorFrame.starts
    rotorPacket(6,8,speed)
    assert(s.RotorFrame.starts==frameStarts+1 and not s.OpenRotor.playing)
    for v,old in pairs(before) do
        assert(v.playing==old.playing and v.starts==old.starts and
               v.gain==old.gain and v.pitch==old.pitch, v.name.." changed outside with door fit")
    end
end
e:update(1,1.44,0,(7*1048576+35*16384+16383)/8388608,0,80)
assert(world.slap.gain*1.2<3 and world.wash.gain<3)
checkBuffet(2.95,false)
local oldDisc,oldFrame=s.OpenRotor,s.RotorFrame
env.onEvent_cockpitDestroy()
assert(oldDisc.destroyed and oldFrame.destroyed and not next(s))
assert(not e.cabinBeat and world.BuffetHub.playing)
assert(world.thump.playing and world.slap.starts==starts)
local function outside(n,flags,blade)
    local packet=(7*1048576+flags*16384+blade*1024+.5)/8388608
    e:update(n,1,0,packet,0,0)
    checkDistant()
end
outside(.64,35,0)
local idle,quiet,plays=air.Exhaust.gain,world.slap.gain,air.Exhaust.starts
assert(air.Exhaust.playing and idle>0 and idle<1.2 and world.tail.playing)
outside(.9,35,14)
assert(air.Exhaust.starts==plays and air.Exhaust.gain==2.55*worldTrim and air.Exhaust.pitch==1)
assert(world.slap.gain>quiet*5 and world.slap.starts==starts)
outside(.9,35,15)
assert(not world.tail.playing and air.Exhaust.playing)
outside(.9,1,0)
assert(not air.Exhaust.playing and air.Turbine.playing,"No nozzle roar during coast")
outside(.8,25,0)
assert(not air.Exhaust.playing and not air.Turbine.playing)
outside(.8,35,0)
assert(air.Exhaust.playing)
e:update(.8,1,0,nil,0,0)
assert(not air.Exhaust.playing and not air.Burn.playing,"No estimate after a tagged feed drops")
outside(.8,35,0)
e:DBGstop()
checkDistant()
for _,source in pairs(e.distant) do assert(not source.playing) end
assert(not air.Exhaust.playing)
for name in pairs(created) do assert(played[name],"Unused sound source: "..name) end
local manifest=assert(io.open((AH6L_TEST_ROOT or "./").."Build/runtime.json","r"))
local files=manifest:read("*a")
manifest:close()
-- Radio static, aircraft mute, switch and warning are owned outside the sounder.
local other={AH6L_NONE=true,AH6L_Contactor=true,AH6L_EngineWarning=true,AH6L_CautionTest=true,
             AH6L_ADFStatic=true,
             AH6L_GripOpen=true,AH6L_GripClose=true,AH6L_GripStop=true,
             AH6L_ReignTest=true,AH6L_ReignReturn=true,AH6L_ReignTicks=true,
             AH6L_Toggle=true,AH6L_ToggleDown=true,AH6L_CutoffOpen=true,AH6L_CutoffLock=true}
for name in files:gmatch('"Sounds/sdef/([^"]+)%.sdef"') do
    assert(played[name] or other[name],"Unplayed sound definition: "..name)
    played[name]=nil
end
assert(not next(played),"Missing sound definition: "..tostring(next(played)))
print("PASS: audio carrier, dry cranking, retry, release, catch, hot entry and source cleanup")
print("PASS: airborne engine continuity, local cabin sources, aft exhaust and RPM fallback")
print("PASS: sustained flame and powered drive, continuous release, rotor and accessories")
print("PASS: fuel cutoff, falling turbine pitch, electrical shutdown and rotor freewheel")
