-- Collect source commands from the aircraft scripts. No simulator or audio device.
local api = {ContextCockpit="reinforcement"}
ED_AudioAPI = api
local sources = {}
function api.createHost(context) return context end
function api.setHostPosition() end
function api.createSource(host,name)
    local s = {host=host, name=assert(name:match("^AH6L_(.+)$")), gain=1, pitch=1}
    sources[#sources+1] = s
    return s
end
function api.setSourceGain(s,v) s.gain=v end
function api.setSourcePitch(s,v) s.pitch=v end
function api.isSourcePlaying(s) return s.playing end
function api.playSourceLooped(s) s.playing=true end
function api.playSourceOnce(s) s.hit=true end
function api.stopSource(s) s.playing=false; s.hit=false end

local load = dofile
function dofile(name)
    if name=="AH6L_SoundTools.lua" then name=ROOT.."Sounds/Sounders/"..name end
    return load(name)
end
dofile(ROOT.."Sounds/Sounders/Aircraft/Engines/AH6L_Engine.lua")
local e = engine:new()
e:init(1,"world")
local arguments, params = {}, {}
function get_param_handle(name) return {get=function() return params[name] or 0 end} end
function get_cockpit_draw_argument_value(n) return arguments[n] or 0 end
function create_sound_host()
    return {create_sound=function(_,name)
        local s=api.createSource("switch",name)
        s.stop, s.play_once, s.play_continue = api.stopSource, api.playSourceOnce, api.playSourceLooped
        function s:update(pitch,gain) self.pitch=pitch; self.gain=gain end
        return s
    end}
end
local switches
-- DCS keeps the player's cockpit hosts alive across camera changes.
e:createSoundsCpt("cabin","structure")
if VIEW~="outside" then
    LockOn_Options = {script_path=ROOT.."Cockpit/Scripts/"}
    switches=dofile(LockOn_Options.script_path.."Systems/SwitchClicks.lua")
    switches.initialize()
end

-- Representative battery start, expressed in 50 ms ticks. The optional pump
-- stays off. Advance the grip at 12% N1, release the starter at 58%.
local spool = {
    -- tick, N1, Nr
    {0,0,0}, {40,0,0}, {140,.12,0}, {152,.14,0}, {220,.22,.025},
    {300,.30,.095}, {460,.44,.24}, {620,.55,.41}, {660,.58,.46},
    {730,.64,.55}, {800,.64,.63}, {840,.64,.63},
}
local function rpm(t)
    for i=2,#spool do
        local a,b=spool[i-1],spool[i]
        if t<=b[1] then
            local f=(t-a[1])/(b[1]-a[1])
            return a[2]+f*(b[2]-a[2]), a[3]+f*(b[3]-a[3])
        end
    end
    error("Outside startup profile")
end

return function(t,n1,nr,speed,blade,cyclic)
    local flags=35 -- DC, inverter and combustion
    if t~=nil then
        n1,nr=rpm(t)
        local battery,starter,burning = t>=10,t>=40 and t<660,t>=152
        flags=(battery and 1 or 0)+(t>=700 and 2 or 0)+(starter and 24 or 0)+(burning and 32 or 0)
        params.DC_Bus_Voltage=battery and 24 or 0
        params.ENG_STARTER_ENGAGED=starter and 1 or 0
        params.ENG_IGNITER_POWERED=starter and 1 or 0
        params.ENG_COMBUSTION=burning and 1 or 0
        arguments[17]=battery and 1 or 0
        arguments[18]=t>=688 and 1 or 0
        arguments[19]=t>=700 and 1 or 0
        arguments[154]=math.max(-1,math.min(0,(t-152)/12))
        arguments[155]=t<152 and 1 or 0
        if switches then switches.update(.05) end
    end
    -- Rotor-aware carrier from Systems/BuffetAudio.h. Zero regime buffet.
    local tag=VIEW=="closed" and 6 or 7
    local carrier=(tag*1048576+flags*16384+blade*1024+cyclic+.5)/8388608
    e:update(n1,nr,0,carrier,0,speed)
    for _,s in ipairs(sources) do
        if s.playing or s.hit then
            if VIEW~="outside" or s.host=="world" then
                capture(s.name,s.host,s.gain,s.pitch,s.hit==true)
            end
            s.hit=false
        end
    end
end
