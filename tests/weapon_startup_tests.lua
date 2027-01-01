-- Lua 5.1-compatible tests of the actual Weapons.lua controller.
-- Cockpit, DCS seeker feedback and display are mocked; use the real seeker Lua.
local root = AH6L_TEST_ROOT or "./"
local realLoadfile = loadfile
local scenarios = 0

local function scenario(birth, clickableCallbacks)
    local env = setmetatable({}, {__index=_G})
    env._G = env
    local clicked, launches, panel, handles = {}, {}, {}, {}
    local published
    local loadout = "guns"
    local voltage = 28
    local selections, tones = {}, {}
    local leftCount = 2
    local dev = {}
    function dev:select_station(station) selections[#selections+1]=station end
    function dev:performClickableAction(command, value)
        clicked[#clicked+1] = {command, value}
        if clickableCallbacks then env.SetCommand(command, value) end
    end
    function dev:listen_command() end
    function dev:listen_event() end
    function dev:emergency_jettison() error("Unexpected jettison") end
    function dev:get_station_info(station)
        if station ~= 0 and station ~= 1 and station ~= 4 and station ~= 5 then return nil end
        if loadout=="stingers" and (station==0 or station==5) then
            return {CLSID=station==0 and "OH58D_FIM_92_L" or "OH58D_FIM_92_R",
                count=station==0 and leftCount or 2,
                weapon={level2=env.wsType_Missile,level3=env.wsType_AA_Missile}}
        end
        local rocket = loadout == "mixed" and (station == 0 or station == 5)
        return {CLSID="{TEST_STORE}", count=100, weapon={level2=rocket and env.wsType_NURS or env.wsType_Shell}}
    end
    function dev:launch_station(station) launches[#launches+1] = station end
    env.LockOn_Options = {script_path=root.."Cockpit/Scripts/", common_script_path="mock/",
        init_conditions={birth_place=birth}}
    env.GetSelf = function() return dev end
    env.GetDevice = function(id)
        assert(id == 0)
        return {set_argument_value=function(_, argument, value) panel[argument]=value end}
    end
    env.make_default_activity = function(dt) assert(dt == .06) end
    env.get_model_time = function() return 0 end
    env.create_sound_host = function(_,context)
        assert(context=="HEADPHONES")
        return {create_sound=function(_,path)
            local name=path:match("Aircrafts/Cockpits/(.+)")
            assert(name=="AIM9" or name=="SidewinderHigh")
            tones[name]=false
            return {update=function() end,stop=function() tones[name]=false end,
                play_continue=function() tones[name]=true end}
        end}
    end
    env.set_aircraft_draw_argument_value = function() end
    env.get_param_handle = function(name)
        if not handles[name] then
            local value = 0
            handles[name] = {get=function() return name == "DC_Bus_Voltage" and voltage or value end,
                set=function(_, v) value=v end}
        end
        return handles[name]
    end
    env.dofile = function(path)
        if path == "mock/devices_defs.lua" then return end
        if path == "mock/../../../Database/wsTypes.lua" then
            env.wsType_Shell, env.wsType_NURS, env.wsType_Missile = 1, 2, 3
            env.wsType_AS_Missile, env.AGM_114K, env.wsType_AA_Missile = 4, 5, 7
            return
        end
        if path == env.LockOn_Options.script_path.."Systems/WeaponInterfaceDiagnostics.lua" then
            return {new=function() return {update=function() end} end}
        end
        if path == env.LockOn_Options.script_path.."Systems/StoresDisplay.lua" then
            return {new=function() return function(state) published=state end end}
        end
        assert(path == env.LockOn_Options.script_path.."command_defs.lua"
            or path == env.LockOn_Options.script_path.."Systems/StingerSeeker.lua"
            or path == env.LockOn_Options.script_path.."Systems/ElectricalPower.lua", path)
        local chunk = assert(realLoadfile(path)); setfenv(chunk, env); return chunk()
    end
    local controller = assert(realLoadfile(root.."Cockpit/Scripts/Systems/Weapons.lua"))
    setfenv(controller, env); controller()
    local c = env.device_commands
    local hot = birth == "GROUND_HOT" or birth == "AIR_HOT"
    env.post_initialize()
    local values, positions = {}, {}
    for index, pair in ipairs(clicked) do
        values[pair[1]] = pair[2]
        positions[pair[1]] = index
        if pair[1] == c.MasterArm then assert(pair[2] == 0, "Startup must never arm master") end
    end
    for _, command in ipairs({c.AMSPwrSw, c.LftGunPwr, c.RhtGunPwr, c.LftGunArm,
        c.RhtGunArm, c.LftGunMode, c.RhtGunMode}) do
        assert(values[command] == (hot and 1 or 0), "Incorrect startup switch")
        assert(positions[c.MasterArm] < positions[command], "Master SAFE must precede gate setup")
    end
    assert(values[c.MasterArm] == 0)
    assert(published.arm == false and published.power == hot)
    for _, side in ipairs({published.left, published.right}) do
        assert(side.power == hot and side.arm == hot and side.normal == hot)
    end
    local function tick(expected)
        launches = {}; env.update(); assert(#launches == expected, "Unexpected launch count: "..#launches)
    end
    env.SetCommand(c.GunTrigger, 1)
    env.SetCommand(c.RocketFireButton, 1)
    for i=1,3 do tick(0) end -- Both triggers held: master SAFE must inhibit all release.
    assert(panel[431] == (hot and 1 or 0) and panel[439] == 0 and panel[440] == 0)
    env.SetCommand(c.MasterArm, 1)
    tick(hot and 4 or 0) -- Positive control: only hot-ready guns can now fire.
    if hot then
        handles.ELEC_CB_LEFT_GUN_OPEN:set(1);tick(2)
        handles.ELEC_CB_WEAPONS_OPEN:set(1);tick(0)
        handles.ELEC_CB_WEAPONS_OPEN:set(0);handles.ELEC_CB_LEFT_GUN_OPEN:set(0);tick(4)
        env.SetCommand(c.GunTrigger, 0)
        loadout = "mixed"
        tick(2) -- Positive rocket control: both outer stations with master ARM.
        env.SetCommand(c.MasterArm, 0)
        tick(0)
        env.SetCommand(c.MasterArm, 1)
        env.SetCommand(c.RocketFireButton, 0)
        env.SetCommand(c.RocketFireButton, 1)
        voltage = 19; tick(0) -- Existing voltage gate remains effective.
        voltage = 28
        env.SetCommand(c.AMSPwrSw, 0); tick(0)
        env.SetCommand(c.AMSPwrSw, 1)
        env.SetCommand(c.LftGunArm, 0); env.SetCommand(c.RhtGunArm, 0); tick(0)
        loadout = "guns"
        env.SetCommand(c.GunTrigger, 1)
        env.SetCommand(c.LftGunMode, 0)
        tick(2) -- CLEAR inhibits left guns; right NORM still permits them.
        assert(launches[1] == 5 or launches[1] == 4)
    end
    env.post_initialize() -- Reset must restore SAFE and clear held trigger/release state.
    tick(0)
    assert(published.arm == false and published.power == hot)
    env.SetCommand(c.MasterArm, 1)
    tick(0) -- No stale trigger may fire after reinitialization either.
    assert(not next(tones),"Non-IR stores must not open seeker audio")
    if hot then
        loadout="stingers"
        env.SetCommand(c.RocketSelector,-1)
        env.SetCommand(c.PairSw,1)
        local native=handles.WS_IR_MISSILE_LOCK
        local cue=handles.AH6L_STINGER_LOCK
        native:set(1)
        tick(0)
        assert(selections[#selections]==0 and tones.AIM9 and not tones.SidewinderHigh and cue:get()==0)
        local first=#selections
        native:set(0)
        for i=1,40 do tick(0) end
        assert(tones.AIM9 and not tones.SidewinderHigh and cue:get()==0)
        native:set(1)
        tick(0)
        assert(not tones.AIM9 and tones.SidewinderHigh and cue:get()==1 and #selections==first)
        env.SetCommand(c.RocketFireButton,1)
        tick(1)
        assert(launches[1]==0 and not tones.AIM9 and not tones.SidewinderHigh and cue:get()==0)
        leftCount=1
        env.SetCommand(c.RocketFireButton,0)
        tick(0)
        assert(tones.AIM9 and cue:get()==0 and #selections==first+1)
        tick(0)
        assert(tones.SidewinderHigh and cue:get()==1)
        env.SetCommand(c.RocketSelector,1)
        tick(0)
        assert(selections[#selections]==5 and cue:get()==0 and tones.AIM9)
        native:set(0)
        tick(0)
        assert(cue:get()==0 and tones.AIM9 and not tones.SidewinderHigh)
        -- A held press during cooldown cannot issue an early second request.
        -- The tone is advisory: DCS owns the result of an unlocked release.
        env.SetCommand(c.RocketFireButton,1)
        for i=5,16 do tick(0) end
        tick(1)
        assert(launches[1]==5 and cue:get()==0)
        env.SetCommand(c.RocketFireButton,0)
        env.CockpitEvent("WeaponRearmComplete")
        assert(selections[#selections]==2 and not tones.AIM9 and not tones.SidewinderHigh)
        env.SetCommand(c.RocketSelector,0)
        env.SetCommand(c.PairSw,0)
        native:set(1)
        tick(0)
        assert(selections[#selections]==0 and cue:get()==0 and tones.AIM9)
        tick(0)
        assert(cue:get()==1 and tones.SidewinderHigh)
        env.SetCommand(c.RocketFireButton,1)
        tick(2)
        assert(launches[1]==0 and launches[2]==5 and cue:get()==0)
        env.SetCommand(c.RocketFireButton,0)
        env.SetCommand(c.MasterArm,0)
        tick(0)
        assert(selections[#selections]==2 and not tones.AIM9 and not tones.SidewinderHigh)
    end
    scenarios = scenarios+1
end

for _, callbacks in ipairs({false, true}) do
    for _, birth in ipairs({"GROUND_COLD", "GROUND_HOT", "AIR_HOT", "UNKNOWN"}) do
        scenario(birth, callbacks)
    end
    scenario(nil, callbacks)
end
print("Weapon startup/master-SAFE checks passed: "..scenarios.." mocked controller scenarios")
