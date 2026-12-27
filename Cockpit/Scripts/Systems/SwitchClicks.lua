-- SPDX-License-Identifier: GPL-3.0-only
-- Observe the moving switches so mouse, bindings and spring returns share
-- one sound path. Some clickable tumblers are actually knobs or handles.
local toggles = {
    10,11,12,14,15,17,18,19,20,21, -- systems and electrical
    23,24,25,26,34,                -- lights, VIDS and fuel display
    59,61,63,65,66,68,113,114,115,116,117,118, -- weapons panel
    86,90,100,101,102,103,104,105,119,120,144, -- radios, TACAN and RWR
    158,159,164,165,               -- both collective grips
}
local bus = get_param_handle("DC_Bus_Voltage")
local testActive = get_param_handle("ENG_REIGN_TEST_ACTIVE")
local cranking = get_param_handle("ENG_STARTER_ENGAGED")
local ignition = get_param_handle("ENG_IGNITER_POWERED")
local combustion = get_param_handle("ENG_COMBUSTION")
local grip = dofile(LockOn_Options.script_path.."Systems/ThrottleAudio.lua")
local host, contactor, toggleUp, toggleDown, release, lock, cautionTest
local reignTest, reignReturn, reignTicks, igniter
local igniterDelay
local positions, powered, settling, unmatched, remaining
local switches = {}

local function detent(value)
    if type(value) ~= "number" or not (value >= -1 and value <= 1) then return end
    if value >= .9 then return 1 end
    if value <= -.9 then return -1 end
    if math.abs(value) <= .1 then return 0 end
    -- Between detents: keep the last known position.
end

-- Report a change only after observing both ends of the travel.
local function binaryChange(arg)
    local pos = detent(get_cockpit_draw_argument_value(arg))
    if pos ~= 0 and pos ~= 1 then return end
    local previous = positions[arg]
    positions[arg] = pos
    if previous ~= nil and previous ~= pos then return pos end
end

local function play(sound)
    if sound then
        sound:stop()
        sound:play_once()
    end
end

function switches.initialize()
    if contactor then contactor:stop() end
    if toggleUp then toggleUp:stop() end
    if toggleDown then toggleDown:stop() end
    if release then release:stop() end
    if lock then lock:stop() end
    if cautionTest then cautionTest:stop() end
    if reignTest then reignTest:stop() end
    if reignReturn then reignReturn:stop() end
    if reignTicks then reignTicks:stop() end
    if igniter then igniter:stop() end
    -- Match the engine sounder's cockpit host and the original BATT pickup.
    host = create_sound_host("AH6L_SWITCHES", "3D", -.7, -.5, 0)
    contactor = host:create_sound("AH6L_Contactor")
    toggleUp = host:create_sound("AH6L_Toggle")
    toggleDown = host:create_sound("AH6L_ToggleDown")
    release = host:create_sound("AH6L_CutoffOpen")
    lock = host:create_sound("AH6L_CutoffLock")
    cautionTest = host:create_sound("AH6L_CautionTest")
    reignTest = host:create_sound("AH6L_ReignTest")
    reignReturn = host:create_sound("AH6L_ReignReturn")
    reignTicks = host:create_sound("AH6L_ReignTicks")
    igniter = host:create_sound("AH6L_Igniter")
    igniterDelay = nil
    grip.initialize(host)
    positions, powered = {}, nil
    settling, unmatched, remaining = .2, nil, 0
end

function switches.update(dt)
    grip.update(dt, settling > 0)
    local battery, generator, up, down = false, false, false, false
    for _,arg in ipairs(toggles) do
        local pos = detent(get_cockpit_draw_argument_value(arg))
        if pos ~= nil then
            local from = positions[arg]
            if from ~= nil and from ~= pos then
                if arg == 17 then
                    battery = true
                else
                    if arg == 18 then generator = true end
                    -- A spring return to centre can travel either way.
                    if pos > from then up = true else down = true end
                end
            end
            positions[arg] = pos
        end
    end
    -- Observe the effective stop, including the automatic return at idle.
    -- A held release or a rejected close below idle leaves it in place.
    local stop = binaryChange(155)
    local testButton = binaryChange(69)
    local reign = binaryChange(13)
    local volts = bus:get()
    local changed = false
    if type(volts) == "number" and volts >= 0 and volts <= 40 then
        local dc = volts > 12
        changed = powered ~= nil and powered ~= dc
        powered = dc
    end
    -- The fifth click faded in the two-second loop in DCS. Trigger the
    -- same single click on pickup and every eight 50 ms updates thereafter.
    local starting = cranking:get() == 1
    if igniter and starting and ignition:get() == 1 and combustion:get() == 0 then
        igniterDelay = igniterDelay and igniterDelay - dt or 0
        if igniterDelay <= 1e-6 then
            play(igniter)
            igniterDelay = igniterDelay + .4
        end
    elseif igniterDelay then
        igniter:stop()
        igniterDelay = nil
    end
    -- Other devices set and animate initial positions after our post_initialize.
    if settling > 0 then
        settling = settling - dt
        return
    end

    if testButton == 1 then play(cautionTest) end
    if reign ~= nil then play(reign == 1 and reignTest or reignReturn) end
    -- The switch can move with no DC. Only the powered test runs the
    -- recorded pulse train; DCS loops it independently of the 20 Hz update.
    if reignTicks then
        if positions[13] == 1 and testActive:get() == 1 and not starting then
            reignTicks:play_continue()
        else
            reignTicks:stop()
        end
    end
    if stop ~= nil then
        if stop == 1 then play(release) else play(lock) end
    end
    if up then play(toggleUp) end
    if down then play(toggleDown) end
    if battery then play(contactor) end

    -- A bus change may lead or follow BATT/GEN by a few frames. Wait for
    -- the actual throw before deciding whether a separate DC click is due.
    remaining = remaining - dt
    if battery or generator then
        if changed or unmatched == "bus" then
            unmatched = nil
        else
            unmatched, remaining = "switch", .15
        end
    elseif changed then
        if unmatched == "switch" then
            unmatched = nil
        else
            if unmatched == "bus" then play(contactor) end
            unmatched, remaining = "bus", .15
        end
    elseif remaining <= 0 and unmatched then
        if unmatched == "bus" then play(contactor) end
        unmatched = nil
    end
end

return switches
