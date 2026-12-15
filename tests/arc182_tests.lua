-- Actual Lua controller; host radio/clickable callbacks mocked, no DCS loaded.
local root = AH6L_TEST_ROOT or "./"
local realLoadfile = loadfile

local function scenario(birth)
    local env = setmetatable({}, {__index=_G})
    env._G = env
    local handles = {}
    local channels = {305.0, 264.125} -- Mission overrides, not manual startup values.
    local dev = {}
    function dev:performClickableAction(command, value) env.SetCommand(command, value) end
    function dev:set_frequency(value) self.frequency = value end
    function dev:get_frequency() return self.frequency end
    function dev:set_modulation(value) self.modulation = value end
    function dev:set_squelch(value) self.squelch = value end
    function dev:set_volume(value) self.volume = value end
    function dev:set_on(value) self.on = value end
    env.GetSelf = function() return dev end
    env.LockOn_Options = {script_path=root.."Cockpit/Scripts/", common_script_path="mock/",
        init_conditions={birth_place=birth}}
    env.require = function(name)
        assert(name == "i_18n")
        return {translate=function(text) return text end}
    end
    env.dofile = function(path)
        if path == "mock/Radio.lua" or path == "mock/mission_prepare.lua" then return end
        local chunk = assert(realLoadfile(path)); setfenv(chunk, env); return chunk()
    end
    env.make_default_activity = function(dt) assert(dt == .5) end
    env.get_aircraft_mission_data = function(name)
        assert(name == "Radio")
        return {[2]={channels=channels}}
    end
    env.get_param_handle = function(name)
        if not handles[name] then
            local value = 0
            handles[name] = {get=function() return value end, set=function(_, v) value=v end}
        end
        return handles[name]
    end
    local controller = assert(realLoadfile(root.."Cockpit/Scripts/Radios/ARC182.lua"))
    setfenv(controller, env); controller()
    local function param(name) return handles[name]:get() end
    assert(param("ARC182_FREQUENCY") == 251000)
    assert(param("ARC182_TUNED_HZ") == 251000000)
    assert(param("ARC182_TUNING_REVISION") == 0)
    env.post_initialize()
    local c = env.device_commands
    local function tuned(kHz)
        assert(param("ARC182_FREQUENCY") == kHz)
        assert(dev.frequency == kHz*1000)
        assert(param("ARC182_TUNED_HZ") == dev.frequency)
    end
    tuned(251000)
    assert(dev.modulation == 0 and param("ARC182_MODULATION") == 0)
    assert(dev.volume == 1 and dev.squelch == true)
    handles.Radio_Bus_Voltage:set(28)
    env.update()
    local hot = birth == "GROUND_HOT" or birth == "AIR_HOT"
    assert(dev.on == hot and param("ARC182_ON") == (hot and 1 or 0))
    env.SetCommand(c.ARC182_mode, .5)
    env.update(); assert(dev.on == true)
    handles.ELEC_CB_ARC182_OPEN:set(1);env.update();assert(dev.on==false and handles.Radio_Bus_Voltage:get()==28)
    handles.ELEC_CB_ARC182_OPEN:set(0);env.update();assert(dev.on==true)
    handles.Radio_Bus_Voltage:set(0)
    env.update(); assert(dev.on == false)

    local revision = param("ARC182_TUNING_REVISION")
    env.SetCommand(c.ARC182_vol, .5)
    tuned(251000) -- Unrelated commands must not restore the old digit state.
    assert(param("ARC182_TUNING_REVISION") == revision)
    env.SetCommand(c.ARC182_freqOnes, 1); tuned(252000)
    assert(param("ARC182_TUNING_REVISION") == revision+1)
    env.SetCommand(c.ARC182_freqOnes, -1); tuned(251000)
    env.SetCommand(c.ARC182_freqTens, 1); tuned(261000)
    env.SetCommand(c.ARC182_freqTenths, 1); tuned(261100)
    env.SetCommand(c.ARC182_freqHundredths, 1); tuned(261125)
    env.SetCommand(c.ARC182_FreqSelType, .4); tuned(243000) -- Guard unchanged.
    env.SetCommand(c.ARC182_FreqSelType, .6)
    assert(dev.frequency == channels[1]*1000000)
    assert(param("ARC182_TUNED_HZ") == dev.frequency)
    assert(param("ARC182_FREQUENCY") == 1 and param("ARC182_DECIMAL") == 0)
    env.SetCommand(c.ARC182_ChannelSel, 1/30)
    assert(dev.frequency == channels[2]*1000000 and param("ARC182_FREQUENCY") == 2)
    env.SetCommand(c.ARC182_FreqSelType, .8); tuned(264125) -- Read mission preset.
    env.SetCommand(c.ARC182_FreqSelType, .2); tuned(261125) -- Retain manual tuning.
    env.SetCommand(c.ARC182_AMFM, 0)
    assert(dev.modulation == 1 and param("ARC182_MODULATION") == 1)
    env.SetCommand(c.ARC182_mode, .75)
    assert(param("ARC182_DF_SELECTED") == 1)
    env.SetCommand(c.ARC182_mode, .5)
    assert(param("ARC182_DF_SELECTED") == 0)
end

for _, birth in ipairs({"GROUND_COLD", "GROUND_HOT", "AIR_HOT"}) do scenario(birth) end
print("ARC-182 startup/tuning/guard/preset checks passed: 3 mocked start scenarios")
