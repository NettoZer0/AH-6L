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
    return {get=function() return params[name] or 0 end,set=noop}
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
        if route=="3D" then
            assert(name=="AH6L_Contactor")
            local click={starts=0,stop=noop}
            function click:play_once() self.starts=self.starts+1 end
            sounds[name]=click
            return click
        end
        assert(route=="HEADPHONES")
        assert(name=="AH6L_EngineWarning","All alerts share the original horn")
        local sound = {playing=false, starts=0, continuations=0}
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
    e.post_initialize()
    assert(opening == expected)
    opening = nil
    e.update()
    assert(opening == expected)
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
check(80,true,"High Nr alone")
assert(horn.starts==2,"New warning after silence starts one new loop")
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
check(1,true,"STARTER cannot mask high rotor RPM")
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
params.ENG_OUT_WARN=0
-- Compare against the actual MFD logic even when FM operating flags and
-- power-turbine speed disagree. Test the raw values before text rounding.
local mfd=e.dofile(scripts.."TGP/flight_data.lua")
params.FLIGHT_RPM_REQUIRED,params.ELEC_GENERATOR_ONLINE=1,1
params.LIM_NR_HIGH,params.LIM_NR_LOW,params.EFM_N2_RPM=1,1,110
for _,nr in ipairs({97.999,98,98.001,100,104.999,105,105.001,105,97,98,-1,201,0/0,math.huge}) do
    params.EFM_NR_RPM=100
    check(1,false,"Reset between boundary cases")
    params.EFM_NR_RPM=nr
    local alert=mfd.frame({dc=24,revision=1,nr=nr,n2=110,nrHigh=1,nrLow=1}).ALERT
    check(1,alert=="LOW ROTOR RPM" or alert=="ROTOR RPM HIGH","MFD comparison "..tostring(nr))
    if nr==98 or nr==105 then assert(not horn.playing) end
end
print("PASS: one repeating horn, four causes, overlap, clearing, power and exact MFD boundaries")

-- Observe real avionics updates, including the initial animation and spring return.
local function expect(count, why, ticks)
    local click=sounds.AH6L_Contactor
    local before=click.starts
    for i=1,ticks or 1 do e.update() end
    assert(click.starts-before==count,why)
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
expect(1,"Generator down")
expect(0,"Steady switches do not replay",8)
params.DC_Bus_Voltage=0
expect(1,"DC dropout leads the animation")
args[17]=.4
expect(0,"Mid-animation")
args[17]=0
expect(0,"One click for BATT down and DC dropout")
args[17]=1
expect(1,"BATT up leads DC pickup")
params.DC_Bus_Voltage=24
expect(0,"One click for BATT up and DC pickup")
args[17],params.DC_Bus_Voltage=0,0
expect(1,"Simultaneous motion and bus change")
expect(0,"Settle",6)
params.DC_Bus_Voltage=28
expect(1,"Independent bus pickup")
params.DC_Bus_Voltage=0
expect(1,"Independent bus dropout")
expect(0,"Dark cockpit",6)
for _,arg in ipairs({10,11,12,14,15,17,18,19,20,21,23,24,25,26,34,59,61,63,65,66,68,
                      86,90,100,101,102,103,104,105,113,114,115,116,117,118,144,158,159,164,165}) do
    args[arg]=.5;expect(0,"Travel "..arg)
    args[arg]=1;expect(1,"Up "..arg)
    expect(0,"Held "..arg,5)
    args[arg]=0;expect(1,"Down "..arg)
end
for _,arg in ipairs({17,23,24,26,63,86,101,102,103,104,158,164}) do
    args[arg]=-1;expect(1,"Lower detent "..arg)
    args[arg]=0;expect(1,"Center return "..arg)
end
for _,arg in ipairs({16,28,31,67,69,73,87,150,151,152,154,155,167,170,171}) do
    args[arg]=1;expect(0,"Other mechanism "..arg)
end
for _,value in ipairs({0/0,math.huge,-2,1.7,.55,0}) do
    args[19]=value;expect(0,"Invalid or incomplete movement")
end
print("PASS: both directions on 40 toggles, spring returns, dark cockpit, DC pairing and silent spawn")
