-- Exercise the real avionics callbacks with no aircraft, audio or disk writes.
local scripts = (AH6L_TEST_ROOT or "./").."Cockpit/Scripts/"
local e = setmetatable({}, {__index=_G})
e._G = e
e.LockOn_Options = {script_path=scripts, init_conditions={birth_place="GROUND_COLD"}}
e.dofile = function(path) return setfenv(assert(loadfile(path)),e)() end
e.require = function(name)
    if name == "lfs" then return {writedir=function() return "" end} end
    assert(name == "Weather")
    return {getTemperatureAndPressureAtPoint=function() return 15,101325 end}
end
local function noop() end
local function zero() return 0 end
local params, sounds = {}, {}
e.get_param_handle = function(name)
    return {get=function() return params[name] or 0 end,set=function(_,value)
        if name=="AH6L_AUDIO_DOORS_FITTED" then params[name]=value end
    end}
end
e.GetSelf = function() return {performClickableAction=noop} end
e.GetDevice = function() return {set_argument_value=noop} end
e.get_base_data = function()
    return {getSelfCoordinates=function() return 0,0,0 end, getPitch=zero,
        getRoll=zero,getRadarAltitude=zero,getMagneticHeading=zero}
end
e.make_default_activity = noop
local args = {}
e.get_cockpit_draw_argument_value = function(arg) return args[arg] or 0 end
e.create_sound_host = function(_,route)
    return {create_sound=function(_,name)
        local grip=name=="AH6L_GripOpen" or name=="AH6L_GripClose"
        local exciter=name=="AH6L_ReignTicks"
        if route=="3D" and not exciter and not grip then
            assert(name=="AH6L_Contactor" or name=="AH6L_Toggle" or name=="AH6L_ToggleDown" or
                   name=="AH6L_ReignTest" or name=="AH6L_ReignReturn" or name=="AH6L_GripStop" or
                   name=="AH6L_CutoffOpen" or name=="AH6L_CutoffLock" or name=="AH6L_CautionTest")
            local click={starts=0,playing=false}
            function click:stop() self.playing=false end
            function click:play_once() self.starts=self.starts+1; self.playing=true end
            sounds[name]=click
            return click
        end
        assert((route=="HEADPHONES" and name=="AH6L_EngineWarning") or
               (route=="3D" and (exciter or grip)),"Keep mechanical audio out of the headset")
        local sound = {playing=false, starts=0, continuations=0}
        function sound:update(pitch,gain)
            assert(grip and pitch>=.88 and pitch<=1 and gain>0 and gain<=1)
            self.pitch,self.gain=pitch,gain
        end
        function sound:stop() self.playing=false end
        function sound:play_continue()
            if not self.playing then self.starts=self.starts+1 end
            self.playing=true
            self.continuations=self.continuations+1
        end
        sounds[name]=sound
        return sound
    end}
end
local visible, opening
e.get_aircraft_draw_argument_value = function(id) assert(id == 1003); return visible end
e.set_aircraft_draw_argument_value = function(id,value)
    assert(id == 38, "Cabin state must leave the model's door selector alone")
    opening = value
end
e.dofile(scripts.."Systems/Avionics.lua")
local function spawn(expected)
    opening = nil
    params.AH6L_AUDIO_DOORS_FITTED=nil
    e.post_initialize()
    assert(opening == expected and params.AH6L_AUDIO_DOORS_FITTED==1-expected)
    opening = nil
    e.update()
    assert(opening == expected and params.AH6L_AUDIO_DOORS_FITTED==1-expected)
end
for _,case in ipairs({{true,0},{1,0},{false,1},{0,1}}) do
    visible = case[2] -- opposite mesh reading during initialization
    e.get_aircraft_property_or_nil = function(name) assert(name=="DoorsOn"); return case[1] end
    spawn(case[2])
end
e.get_aircraft_property_or_nil = nil
e.get_aircraft_property = function() return true end
visible = 0
spawn(0)
e.get_aircraft_property = function() error("unavailable") end
spawn(1)
visible = 1
e.update()
assert(opening == 0, "Pick up a late mesh reading when the property is unavailable")
assert(params.AH6L_AUDIO_DOORS_FITTED==1)
e.get_aircraft_property = nil
spawn(0)
visible = nil
spawn(1)
e.get_aircraft_draw_argument_value = nil
spawn(1)
print("PASS: door fit, both property APIs, legacy defaults and external canopy output")

local horn = sounds.AH6L_EngineWarning
local function check(count,playing,why)
    for i=1,count do
        local before=horn.continuations
        e.update()
        assert(horn.playing==playing,why.." at step "..i)
        assert(horn.continuations==before+(playing and 1 or 0),why.." playback command")
    end
end
params.ELEC_MODEL_SCHEMA,params.ELEC_CAUTION_VOLTAGE=1,24
params.ENG_OUT_WARN=1
check(80,false,"Quiet battery startup with GEN off")
params.EFM_NR_RPM=100
params.ELEC_GENERATOR_SELECTED=1
params.ELEC_GENERATOR_ONLINE=1
check(80,true,"Engine out loops without timed gaps with GEN online")
params.ELEC_GENERATOR_ONLINE,params.FLIGHT_RPM_REQUIRED,params.EFM_NR_RPM=1,1,97
check(3,true,"Low Nr joins engine out")
params.ENG_OUT_WARN=0
check(30,true,"Low Nr continues the same loop")
params.ELEC_GENERATOR_ONLINE=0
check(2,true,"GEN OUT joins low Nr")
params.EFM_NR_RPM=98
check(80,true,"GEN OUT continues alone")
assert(horn.starts==1,"Changing causes must not interrupt the loop")
params.ELEC_GENERATOR_ONLINE=1
check(3,false,"Stop immediately on last warning clear")
params.EFM_NR_RPM=106
check(80,false,"High Nr alone is visual only")
assert(horn.starts==1,"High Nr must not restart the horn")
params.ENG_OUT_WARN=1
check(3,true,"Engine out still sounds at high Nr")
assert(horn.starts==2,"New warning after silence starts one new loop")
params.ELEC_GENERATOR_ONLINE,params.ENG_OUT_WARN=0,0
check(3,true,"GEN OUT still sounds at high Nr")
params.ELEC_CB_CAUTION_OPEN=1
check(25,false,"Caution breaker isolates the horn")
params.ELEC_CB_CAUTION_OPEN,params.ELEC_CAUTION_VOLTAGE=0,12
check(20,false,"No alert at low bus voltage")
params.EFM_NR_RPM,params.ELEC_CAUTION_VOLTAGE,params.ELEC_GENERATOR_ONLINE=105,24,0
params.ELEC_GENERATOR_SELECTED=0
check(1,false,"STARTER at flight throttle is not a generator failure")
params.ENG_OUT_WARN=1
check(1,true,"STARTER cannot mask engine out in flight")
params.ENG_OUT_WARN,params.EFM_NR_RPM=0,97
check(1,true,"STARTER cannot mask low rotor RPM in flight")
params.EFM_NR_RPM=106
check(1,false,"Recovery from low to high Nr stops the horn immediately")
params.EFM_NR_RPM=100
check(1,false,"No remaining warning with STARTER selected")
params.FLIGHT_RPM_REQUIRED=0
params.ENG_STARTER_ENGAGED=1
check(40,false,"Quiet cranking in STARTER")
params.ENG_STARTER_ENGAGED=0
params.ELEC_GENERATOR_SELECTED=1
check(1,true,"GEN selected but never online at idle")
params.ELEC_GENERATOR_ONLINE=1
check(1,false,"Generator restored")
params.ELEC_GENERATOR_ONLINE=0
check(1,true,"Generator trip while GEN remains selected")
params.ELEC_GENERATOR_SELECTED=0
check(1,false,"Switching to STARTER clears a generator trip immediately")
params.ELEC_GENERATOR_SELECTED,params.ELEC_GENERATOR_ONLINE=1,1
check(5,false,"Normal generation before shutdown")
params.ELEC_GENERATOR_SELECTED,params.ELEC_GENERATOR_ONLINE=0,0
check(20,false,"Deliberate GEN to STARTER at idle with starter released")
params.EFM_NR_RPM,params.ENG_OUT_WARN=60,1
check(80,false,"Engine rundown on battery stays quiet in STARTER")
-- Before Start: GEN OUT and ENG OUT share one horn with the engine stopped.
params.EFM_NR_RPM=0
params.ELEC_GENERATOR_SELECTED=1
check(20,true,"GEN up sounds the warning on battery with the starter released")
params.ELEC_GENERATOR_SELECTED=0
check(5,false,"STARTER down silences the horn while the generator remains offline")
params.ENG_OUT_WARN=0
-- Compare against the actual MFD logic even when FM operating flags and
-- power-turbine speed disagree. Test the raw values before text rounding.
local mfd=e.dofile(scripts.."TGP/flight_data.lua")
params.FLIGHT_RPM_REQUIRED,params.ELEC_GENERATOR_ONLINE=1,1
params.LIM_NR_HIGH,params.LIM_NR_LOW,params.EFM_N2_RPM=1,1,110
for _,nr in ipairs({97.999,98,98.001,100,104.999,105,105.001,112,105,97,98,-1,201,0/0,math.huge}) do
    params.EFM_NR_RPM=100
    check(1,false,"Reset between boundary cases")
    params.EFM_NR_RPM=nr
    local alert=mfd.frame({dc=24,revision=1,nr=nr,n2=110,nrHigh=1,nrLow=1}).ALERT
    local low=nr>=0 and nr<98
    local high=nr>105 and nr<=200
    assert((alert=="LOW ROTOR RPM")==low and (alert=="ROTOR RPM HIGH")==high,"MFD indication "..tostring(nr))
    check(1,low,"Only low Nr sounds the rotor horn: "..tostring(nr))
end
print("PASS: low Nr, engine and generator horn, overlap, power and visual-only high Nr")

-- Observe real avionics updates, including the initial animation and spring return.
local function expect(count, why, ticks, kind, ...)
    local before={}
    local expected={["AH6L_"..(kind or "Contactor")]=count}
    for _,other in ipairs({...}) do expected["AH6L_"..other]=count end
    for name,sound in pairs(sounds) do before[name]=sound.starts end
    for i=1,ticks or 1 do e.update() end
    for name,sound in pairs(sounds) do
        if name~="AH6L_EngineWarning" then
            local wanted=expected[name] or 0
            assert(sound.starts-before[name]==wanted,why.." "..name)
        end
    end
end
e.LockOn_Options.init_conditions.birth_place="GROUND_HOT"
spawn(1)
args[17],args[18],params.DC_Bus_Voltage=1,1,28
expect(0,"Silent hot initialization",10)
args[17]=0
expect(1,"BATT down with generator holding DC")
args[17]=1
expect(1,"BATT up with generator holding DC")
args[18]=0
expect(1,"Generator down",1,"ToggleDown")
expect(0,"Steady switches do not replay",8)
params.DC_Bus_Voltage=0
expect(0,"DC dropout waits for the animation")
args[17]=.4
expect(0,"Mid-animation")
args[17]=0
expect(1,"One click for BATT down and DC dropout")
args[17]=1
expect(1,"BATT up leads DC pickup")
params.DC_Bus_Voltage=24
expect(0,"One click for BATT up and DC pickup")
args[17],params.DC_Bus_Voltage=0,0
expect(1,"Simultaneous motion and bus change")
expect(0,"Settle",6)
params.DC_Bus_Voltage=28
expect(1,"Independent bus pickup",5)
params.DC_Bus_Voltage=0
expect(1,"Independent bus dropout",5)
params.DC_Bus_Voltage=28
expect(0,"DC pickup before GEN",3)
args[18]=1
expect(1,"GEN up after DC pickup",1,"Toggle")
expect(0,"No delayed BATT click",5)
args[18]=0
expect(1,"GEN down ahead of DC dropout",1,"ToggleDown")
params.DC_Bus_Voltage=0
expect(0,"No contactor after GEN down",5)
args[18],params.DC_Bus_Voltage=1,28
expect(1,"Simultaneous GEN and pickup",1,"Toggle")
args[18],params.DC_Bus_Voltage=0,0
expect(1,"Simultaneous GEN and dropout",1,"ToggleDown")
expect(0,"Dark cockpit",6)
for _,arg in ipairs({10,11,12,14,15,17,18,19,20,21,23,24,25,26,34,59,61,63,65,66,68,
                      86,90,100,101,102,103,104,105,113,114,115,116,117,118,119,120,144,158,159,164,165}) do
    args[arg]=.5;expect(0,"Travel "..arg)
    args[arg]=1;expect(1,"Up "..arg,1,arg==17 and "Contactor" or "Toggle")
    expect(0,"Held "..arg,5)
    args[arg]=0;expect(1,"Down "..arg,1,arg==17 and "Contactor" or "ToggleDown")
end
for _,arg in ipairs({17,23,24,26,63,86,101,102,103,104,158,164}) do
    args[arg]=-1;expect(1,"Lower detent "..arg,1,arg==17 and "Contactor" or "ToggleDown")
    args[arg]=0;expect(1,"Center return "..arg,1,arg==17 and "Contactor" or "Toggle")
end
for _,arg in ipairs({16,28,31,67,73,87,150,151,152,167,170,171}) do
    args[arg]=1;expect(0,"Other mechanism "..arg)
end
for _,value in ipairs({0/0,math.huge,-2,1.7,.55,0}) do
    args[19]=value;expect(0,"Invalid or incomplete movement")
end
print("PASS: both directions on 42 toggles, spring returns, dark cockpit, DC pairing and silent spawn")

assert(sounds.AH6L_CautionTest)
args[69]=.5;expect(0,"Caution test travel")
args[69]=1;expect(1,"Caution test with power off",1,"CautionTest")
expect(0,"Holding the test button",40)
for _,value in ipairs({.5,0/0,-1,1,0}) do
    args[69]=value;expect(0,"No retrigger during travel or release")
end
params.DC_Bus_Voltage=28
expect(1,"Bus pickup alone",6)
args[69]=1;expect(1,"Second press with power",1,"CautionTest")
spawn(1)
expect(0,"Silent initialization with test button down",10)
args[69]=0;expect(0,"Release after spawn")
print("PASS: one dedicated Caution Lights Test click on press only")

local ticks=assert(sounds.AH6L_ReignTicks)
assert(sounds.AH6L_ReignTest and sounds.AH6L_ReignReturn)
args[13]=.5;expect(0,"Re-ignition switch in transit")
args[13]=1;expect(1,"TEST contact",1,"ReignTest")
assert(not ticks.playing,"Mechanical travel alone cannot start the exciter")
params.ENG_REIGN_TEST_ACTIVE=1
expect(1,"Powered test begins",1,"ReignTicks")
expect(0,"Test loops without repeated switch throws",40)
assert(ticks.playing and ticks.continuations==41)
params.ENG_STARTER_ENGAGED,params.ENG_IGNITER_POWERED=1,1
expect(0,"Powered crank takes over TEST without restarting the recording")
assert(ticks.playing and ticks.starts==1)
params.ENG_IGNITER_POWERED=0
expect(0,"Starter inhibits TEST even below ignition voltage")
assert(not ticks.playing)
local prior=ticks.continuations
params.ENG_IGNITER_POWERED=1;expect(1,"Powered dry crank",1,"ReignTicks")
expect(0,"Dry cranking keeps the same pulse train running",399)
assert(ticks.playing and ticks.starts==2 and ticks.continuations==prior+400)
params.ENG_COMBUSTION=1;expect(0,"Light-off with START held",30)
assert(not ticks.playing)
params.ENG_COMBUSTION=0;expect(1,"Flame lost while cranking",1,"ReignTicks")
params.ENG_IGNITER_POWERED=0;expect(0,"Exciter power loss")
assert(not ticks.playing)
params.ENG_STARTER_ENGAGED=0;expect(1,"Still holding TEST after cranking",1,"ReignTicks")
args[69]=1;expect(1,"Lamp check during TEST",1,"CautionTest")
args[69]=0;expect(0,"Lamp check release leaves ticks alone")
assert(ticks.playing)
params.ENG_REIGN_TEST_ACTIVE=0;expect(0,"Breaker opened")
assert(not ticks.playing)
params.ENG_REIGN_TEST_ACTIVE=1;expect(1,"Power restored",1,"ReignTicks")
args[13]=0;expect(1,"Spring return",1,"ReignReturn")
assert(not ticks.playing,"Release stops ticks even before the FM catches up")
params.ENG_REIGN_TEST_ACTIVE=0
params.DC_Bus_Voltage=0;expect(1,"DC loss",6)
args[13]=1;expect(1,"Unpowered TEST",1,"ReignTest")
expect(0,"No ticks on a dead bus",10)
args[13]=0;expect(1,"Unpowered return",1,"ReignReturn")
print("PASS: two recorded auto re-ignition contacts, powered ticking and independent lamp test")

params.ENG_STARTER_ENGAGED,params.ENG_IGNITER_POWERED=1,1
expect(1,"Cranking without TEST",1,"ReignTicks")
expect(0,"No loop restart while cranking",7)
params.ENG_STARTER_ENGAGED=0;expect(0,"Starter release")
assert(not ticks.playing)
params.ENG_STARTER_ENGAGED=1;expect(1,"Second crank",1,"ReignTicks")
params.ENG_STARTER_ENGAGED,params.ENG_IGNITER_POWERED=0,0
spawn(1)
assert(not ticks.playing and not sounds.AH6L_ReignTicks.playing,"Respawn clears the old exciter")

-- Drive arguments 154 and 155 from the production throttle controller, including re-entry.
local commands={throttleIdleCutoff=155,throttle=154}
local input
e.dispatch_action=noop
local dev={performClickableAction=function(_,arg,value)
    args[arg]=value
    if arg==155 then input.observeStop(value) else input.observeThrottle(value) end
end}
input=e.dofile(scripts.."Systems/ThrottleInput.lua")(dev,commands,37.5)
e.LockOn_Options.init_conditions.birth_place="GROUND_COLD"
spawn(1)
input.reset(true)
args[154],args[155]=-1,1
expect(0,"Silent cold release",10)
input.axis(1);input.observeStop(0);expect(0,"Rejected closure below idle")
input.axis(.25);expect(1,"Automatic return at idle",1,"CutoffLock","GripOpen")
input.axis(.25);expect(0,"No repeated return")
input.hold(1);expect(1,"Hold opens stop",1,"CutoffOpen")
input.hold(1);input.axis(1);input.hold(0);expect(1,"Remains released at cutoff",1,"GripClose","GripStop")
input.manual(0);expect(1,"Manual upward crossing",1,"CutoffLock","GripOpen")
input.toggleStop();expect(1,"Toggle release",1,"CutoffOpen")
for _,value in ipairs({.4,-1,0/0,1.5,1}) do
    args[155]=value;expect(0,"Ignore travel and invalid idle-stop states")
end
dev:performClickableAction(155,0);expect(1,"Mouse relock",1,"CutoffLock")
print("PASS: separate idle-stop release and automatic return, cold spawn, holds and corrections")

local left,right=sounds.AH6L_GripOpen,sounds.AH6L_GripClose
assert(left and right and sounds.AH6L_GripStop)
input.legacyAxis(-.8);expect(1,"Legacy axis opening",1,"GripOpen")
input.manual(.998);expect(1,"Keyboard upper limit",1,"GripStop")
expect(0,"Quiet full travel",6)
assert(not left.playing and not right.playing)
for _,v in ipairs({1,.995,.99,.999,1}) do
    input.manual(v); expect(0,"Upper stop jitter")
end
input.legacyAxis(.5);expect(1,"Legacy axis closing",1,"GripClose")
input.axis(1);expect(0,"Blocked at idle, no end contact")
assert(args[154]==0)
expect(0,"No friction after settling",5)
assert(not right.playing)
input.hold(1);expect(1,"Stationary hardware releases into cutoff",1,"CutoffOpen","GripClose","GripStop")
expect(0,"Quiet at cutoff",5)
for _,v in ipairs({-.998,-.99,-1,-.997,-1}) do
    input.manual(v);expect(0,"Lower stop jitter")
end
input.manual(-.95);expect(1,"Slow opening below idle",1,"GripOpen")
local slow,low=left.gain,left.pitch
assert(math.abs(slow-.3^.55)<1e-6 and math.abs(low-(.88+.12*math.sqrt(.3)))<1e-6)
input.manual(-.4);expect(0,"Faster turn raises level without restart")
assert(left.gain>slow and left.gain==1 and left.pitch>low and left.pitch==1)
for _,v in ipairs({-.2,0,.1,.4,.8}) do
    input.manual(v);expect(0,"Continuous opening through idle")
    assert(left.playing and not right.playing)
end
input.manual(1);expect(1,"Physical upper end",1,"GripStop")
input.manual(.9);expect(1,"Immediate reversal",1,"GripClose")
assert(right.playing and not left.playing)
assert(math.abs(right.gain-(200/225)^.55)<1e-6 and right.pitch<1)
for _,v in ipairs({.5,.2,0,-.3,-.9}) do
    input.manual(v);expect(0,"Continuous return through idle")
    assert(right.playing and not left.playing)
end
input.manual(-1);expect(1,"Physical lower end",1,"GripStop")
expect(0,"No repeated impact or sustained rubbing",10)
assert(not right.playing)
for _,v in ipairs({0/0,math.huge,-2,1.1,.4,.402,.397,.4}) do
    args[154]=v;expect(0,"Bad input, reacquisition or stationary noise")
end
input.manual(.405);expect(0,"Sub-threshold keyboard step")
input.manual(.41);expect(1,"Accumulated keyboard steps",1,"GripOpen")
for i=1,10 do
    input.manual(.41+i*.005);expect(0,"Steady slow steps without restarts")
    assert(left.playing and math.abs(left.gain-.05^.55)<1e-6)
end
expect(0,"Slow motion stops",4)
assert(not left.playing)
input.manual(.48);expect(1,"Resume opening",1,"GripOpen")
args[154]=1
spawn(1)
assert(not left.playing)
expect(0,"Spawn with grip fully open",8)
print("PASS: directional throttle friction, speed, reversal, idle crossing, separate contacts and jitter")
