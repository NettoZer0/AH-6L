-- SPDX-License-Identifier: GPL-3.0-only
-- Observe the moving switches so mouse, bindings and spring returns share
-- one sound path. Some clickable tumblers are actually knobs or handles.
local toggles = {
    10,11,12,14,15,17,18,19,20,21, -- systems and electrical
    23,24,25,26,34,                -- lights, VIDS and fuel display
    59,61,63,65,66,68,113,114,115,116,117,118, -- weapons panel
    86,90,100,101,102,103,104,105,144, -- radios and RWR
    158,159,164,165,               -- both collective grips
}
local bus = get_param_handle("DC_Bus_Voltage")
local host, click
local positions, powered, settling, unmatched, remaining
local switches = {}

local function detent(value)
    if type(value) ~= "number" or not (value >= -1 and value <= 1) then return end
    if value >= .9 then return 1 end
    if value <= -.9 then return -1 end
    if math.abs(value) <= .1 then return 0 end
    -- Between detents: keep the last known position.
end

function switches.initialize()
    if click then click:stop() end
    -- Match the engine sounder's cockpit host and the original BATT pickup.
    host = create_sound_host("AH6L_SWITCHES", "3D", -.7, -.5, 0)
    click = host:create_sound("AH6L_Contactor")
    positions, powered = {}, nil
    settling, unmatched, remaining = .2, nil, 0
end

function switches.update(dt)
    local moved, powerSwitch = false, false
    for _,arg in ipairs(toggles) do
        local pos = detent(get_cockpit_draw_argument_value(arg))
        if pos ~= nil then
            if positions[arg] ~= nil and positions[arg] ~= pos then
                if arg == 17 or arg == 18 then powerSwitch = true else moved = true end
            end
            positions[arg] = pos
        end
    end
    local volts = bus:get()
    local changed = false
    if type(volts) == "number" and volts >= 0 and volts <= 40 then
        local dc = volts > 12
        changed = powered ~= nil and powered ~= dc
        powered = dc
    end
    -- Other devices set and animate initial positions after our post_initialize.
    if settling > 0 then
        settling = settling - dt
        return
    end

    -- The DC contactor can change a few frames before or after BATT/GEN
    -- reaches its stop. Merge only those paired events, never two throws.
    remaining = remaining - dt
    if changed and powerSwitch then
        moved, unmatched = true, nil
    elseif changed or powerSwitch then
        local event = changed and "bus" or "switch"
        if remaining >= 0 and unmatched and unmatched ~= event then
            unmatched = nil
        else
            moved, unmatched, remaining = true, event, .15
        end
    end
    if moved and click then
        click:stop()
        click:play_once()
    end
end

return switches
