-- SPDX-License-Identifier: GPL-3.0-only
-- Listen to the effective grip animation, including mouse and keyboard travel.
-- The idle collar (155) has its own contacts in SwitchClicks.
local grip = {}
local opening, closing, impact, moving
local angle, endpoint, level, pitch

local function silence()
    if moving then moving:stop() end
    moving, level = nil, 0
end

function grip.initialize(host)
    silence()
    if impact then impact:stop() end
    opening = host:create_sound("AH6L_GripOpen")
    closing = host:create_sound("AH6L_GripClose")
    impact = host:create_sound("AH6L_GripStop")
    angle, endpoint = nil, nil
end

function grip.update(dt, settling)
    local value = get_cockpit_draw_argument_value(154)
    if type(value) ~= "number" or not (value >= -1 and value <= 1) then
        silence()
        angle, endpoint = nil, nil
        return
    end

    -- 60 degrees below idle, 100 above. Keyboard advance tops out at .998.
    local current = value * (value < 0 and 60 or 100)
    local contact
    if value >= .99799 then contact = 1
    elseif value <= -.99999 then contact = -1 end
    if settling or not angle then
        angle, endpoint = current, contact
        return
    end

    -- Leave the stop by two degrees before another contact can sound.
    local delta = current - angle
    if endpoint == 1 and current > 98 or endpoint == -1 and current < -58 then
        delta = 0
    else
        endpoint = contact
        if contact and impact then
            impact:stop()
            impact:play_once()
        end
    end

    -- Accumulate tiny steps at rest. Once turning, follow smaller steps in
    -- the same direction so that slow keyboard travel doesn't chatter.
    local sound, limit = opening, 200
    if delta < 0 then sound, limit = closing, 225 end
    local distance = math.abs(delta)
    if distance >= .65 or (moving and moving == sound and distance >= .2) then
        angle = current
        if moving ~= sound then
            silence()
            moving = sound
        end
        -- The samples represent a brisk turn. Most of the change with
        -- angular speed is in level; keep the low-mid pitch shift small.
        local rate = math.min(1, distance / (limit * dt))
        pitch = .88 + .12 * math.sqrt(rate)
        level = math.max(rate ^ .55, level * .65)
    elseif moving then
        level = level * .35
        if level < .06 then silence() end
    end
    if moving then
        moving:update(pitch, level, 0)
        moving:play_continue()
    end
end

return grip
