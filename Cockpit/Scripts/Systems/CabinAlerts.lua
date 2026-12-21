-- SPDX-License-Identifier: GPL-3.0-only
-- Headset alerts are independent of the cabin mix and the lamp test.
local power = dofile(LockOn_Options.script_path.."Systems/ElectricalPower.lua")("CAUTION")
local engineOut = get_param_handle("ENG_OUT_WARN")
local rotor = get_param_handle("EFM_NR_RPM")
local flight = get_param_handle("FLIGHT_RPM_REQUIRED")
local selected = get_param_handle("ELEC_GENERATOR_SELECTED")
local online = get_param_handle("ELEC_GENERATOR_ONLINE")
local host, horn
local alerts = {}

local function updateHorn(active)
    if not horn then return end
    -- DCS loops the sweep on its audio clock. A timed stop can cut into the next sweep.
    if active then horn:play_continue() else horn:stop() end
end

function alerts.initialize()
    if horn then horn:stop() end
    host = create_sound_host("AH6L_HORN", "HEADPHONES", 0, 0, 0)
    horn = host:create_sound("AH6L_EngineWarning")
end

function alerts.update()
    if power:get() <= 12 then
        updateHorn(false)
        return
    end
    local required = flight:get() == 1
    -- Use the MFD's unrounded Nr percentage. LIM_NR_* diagnostics use
    -- different operating limits. Inhibit low Nr at normal ground idle.
    local nr = rotor:get()
    local valid = type(nr) == "number" and nr >= 0 and nr <= 200
    local rotorWarning = valid and (nr > 105 or (required and nr < 98))
    local genSelected = selected:get() == 1
    local engineWarning = engineOut:get() == 1 and (required or genSelected)

    -- STARTER deselects GEN even when the starter button is released.
    local genOut = genSelected and online:get() == 0
    updateHorn(rotorWarning or engineWarning or genOut)
end

return alerts
