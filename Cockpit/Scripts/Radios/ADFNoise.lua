-- SPDX-License-Identifier: GPL-3.0-only
-- One headset loop for all monitored DF receivers. Never a signal-valid flag.
local levels = {}
for i, radio in ipairs({'ARC186','ARC182','ARC210'}) do
    levels[i] = get_param_handle(radio..'_DF_NOISE')
end
local host, loop, playing
local noise = {}

function noise.stop()
    if playing then loop:stop() end
    playing = false
end

function noise.initialize()
    noise.stop()
    host = create_sound_host('AH6L_DF', 'HEADPHONES', 0, 0, 0)
    loop = host and host:create_sound('AH6L_ADFStatic')
end

function noise.update(mix, powered)
    if not loop or not powered then return noise.stop() end
    local power = 0
    for i, handle in ipairs(levels) do
        local gain = handle:get()
        if type(gain)=='number' and gain>0 and gain<=1 then
            power = power + (gain * mix['monitor'..i])^2
        end
    end
    local level = mix.master * math.min(1, math.sqrt(power))
    if level <= 0 then return noise.stop() end
    loop:update(1, level, 0)
    if not playing then
        loop:play_continue()
        playing = true
    end
end

return noise
