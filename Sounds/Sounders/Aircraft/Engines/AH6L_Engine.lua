dofile("AH6L_SoundTools.lua")

-- World sound layers: edit gain/pitch here to tune each contribution.
-- Gains include the former master, engine boost and fixed per-layer factors,
-- preserving the existing mix. Runtime RPM/airspeed/cue envelopes still apply;
-- SDEF gains and DCS listener settings are separate and unchanged.
local SOUND_LAYERS = {
    rotor         = {gain = 0.0,    pitch = 1.0}, -- Disabled synthesized rotor.
    thump         = {gain = 1.5,    pitch = 1.0}, -- Original Rotor.wav.
    engine_l      = {gain = 1.25,   pitch = 1.0}, -- EngineTV3117InL.
    engine_r      = {gain = 1.25,   pitch = 1.0}, -- EngineTV3117InR.
    turbine_l     = {gain = 2.0,    pitch = 1.0}, -- EngineTV3117L.
    turbine_r     = {gain = 2.0,    pitch = 1.0}, -- EngineTV3117R.
    start         = {gain = 4.0,    pitch = 1.0},
    slap          = {gain = 15.0,   pitch = 1.0},
    wash          = {gain = 20.0,   pitch = 1.0},
    whistle       = {gain = 0.1,    pitch = 1.15},
    cyclic_buffet = {gain = 5.0,    pitch = 5.0},
    regime_buffet = {gain = 5.1,    pitch = 5.0},
}
-- Startup pitch envelope before its layer multiplier (not volume controls).
local START_PITCH_BASE = 0.5
local START_PITCH_RPM_MULT = 0.5
-- Presentation-only phase detection from normalized gas-producer RPM. The
-- engine model changes to its running fuel schedule at 58% N1 (Systems/Engine.h).
local START_RUNNING_RPM = 0.58
local START_FADE_RPM = 0.45
local START_STOPPED_RPM = 0.01

-- Audio carrier reserved in the FM thrust outputs; not physical thrust.
-- Wire format shared with Systems/BuffetAudio.h. No cockpit API dependency.
local function decodeCarrier(value)
    if type(value)~='number' or value~=value or value<0 or value>=1 then return 0,0,false end
    local word=math.floor(value*8388608+.5)
    local tag, data=math.floor(word/1048576),word%1048576
    if tag==7 then
        local a,b=(data%128)/127,(math.floor(data/128)%128)/127
        return a*a,b*b,true,math.floor(data/16384)
    elseif tag==5 then -- buffet-only FM
        return (data%1024)/1023,math.floor(data/1024)/1023,true
    end
    return 0,0,false
end

engine = {number = 0, EXT_ROTOR_IN_CPT = 0.9}

function engine:new()
    local o = {exterior = {}, cockpit = {}}
    setmetatable(o, self)
    self.__index = self
    return o
end

function engine:initNames()
    self.rotor_name = "AH6L_RotorExt"
    self.rotor_cpt_name = "AH6L_RotorInt"
    self.thump_name = "AH6L_RotorThumpExt"
    self.thump_cpt_name = "AH6L_RotorThumpInt"
    self.slap_cpt_name = "AH6L_RotorSlapInt"
    self.wash_cpt_name = "AH6L_BladeWashInt"
    self.whistle_cpt_name = "AH6L_RotorWhistleInt"
    self.engine_name = "AH6L_EngineTV3117L"
    self.engine_r_name = "AH6L_EngineTV3117R"
    self.start_name = "AH6L_EngineTV3117Start"
end

function engine:initCptNames()
    self.engine_l_cpt_name = "AH6L_EngineTV3117InL"
    self.engine_r_cpt_name = "AH6L_EngineTV3117InR"
end

function engine:init(number, host)
    self.number = number
    self.startPhase = 'waiting'
    self.startPreviousCore = nil
    self:initNames()
    self:initCptNames()
    self:createSounds(host)
end

function engine:createSounds(host)
    self.exterior.rotor = ED_AudioAPI.createSource(host, self.rotor_name)
    -- Retain the existing SDEFs and WAVs on the world host.
    self.exterior.thump = ED_AudioAPI.createSource(host, self.thump_cpt_name)
    self.exterior.engine_l = ED_AudioAPI.createSource(host, self.engine_l_cpt_name)
    self.exterior.engine_r = ED_AudioAPI.createSource(host, self.engine_r_cpt_name)
    self.exterior.slap = ED_AudioAPI.createSource(host, self.slap_cpt_name)
    self.exterior.wash = ED_AudioAPI.createSource(host, self.wash_cpt_name)
    self.exterior.whistle = ED_AudioAPI.createSource(host, self.whistle_cpt_name)
    self.exterior.cyclic_buffet = ED_AudioAPI.createSource(host, "AH6L_CyclicBuffet")
    self.exterior.regime_buffet = ED_AudioAPI.createSource(host, "AH6L_RegimeBuffet")
    self.exterior.turbine_l = ED_AudioAPI.createSource(host, self.engine_name)
    self.exterior.turbine_r = ED_AudioAPI.createSource(host, self.engine_r_name)
    self.exterior.start = ED_AudioAPI.createSource(host, self.start_name)
end

function engine:createSoundsCpt(hostCpt)
    -- Even the TV3117 "In" pair lives on the world host and would be
    -- audible through open doors. Silence all five before starting cabin audio.
    self.inCockpit = true
    for _,key in ipairs({"start","engine_l","engine_r","turbine_l","turbine_r"}) do
        local source = self.exterior[key]
        if source then ED_AudioAPI.stopSource(source) end
    end
    self.cabinFlags = nil
    for _,name in ipairs({"Inverter","Pump","StarterRelay","StarterMotor",
                          "Igniter","CoreWhine","CoreSweep","LightOff","Burn","GasFlow","DriveWhine",
                          "Turbine","GearMesh","Accessory"}) do
        self.cockpit[name] = ED_AudioAPI.createSource(hostCpt,"AH6L_"..name)
    end
end

function engine:destroySoundsCpt()
    self.inCockpit = false
    self.cabinFlags = nil
    for key, source in pairs(self.cockpit) do
        ED_AudioAPI.stopSource(source)
        ED_AudioAPI.destroySource(source)
        self.cockpit[key] = nil
    end
end

function engine:DBGstop()
    self.cabinFlags = nil
    for _, sources in ipairs({self.exterior, self.cockpit}) do
        for _, source in pairs(sources) do
            ED_AudioAPI.stopSource(source)
        end
    end
end

local function on(flags,bit)
    return math.floor(flags/bit)%2==1
end

-- +9 dB for the cockpit engine group only. Keep electrical and world levels separate.
local CABIN_ENGINE_GAIN = 10^(9/20)
-- The core sample carries a factor of two so the live gain stays below
-- 3 even at full spool. Compensate at low speed to keep the cranking mix.
local CORE_TRIM = 10^(6/20)
local RUN_GAIN = 2.94

local function strike(source,pitch,gain)
    if not source then return end
    ED_AudioAPI.stopSource(source)
    ED_AudioAPI.setSourcePitch(source,pitch)
    ED_AudioAPI.setSourceGain(source,gain)
    ED_AudioAPI.playSourceOnce(source)
end

function engine:updateCabin(flags,core,rotor)
    local s,prev=self.cockpit,self.cabinFlags
    self.cabinFlags=flags
    if not prev or not flags then self.coast=nil end
    if not flags then
        if prev then
            for _,source in pairs(s) do ED_AudioAPI.stopSource(source) end
        end
        return
    end
    -- SwitchClicks.lua handles the DC contactor and mechanical toggles together.
    local inverter,pump=on(flags,2),on(flags,4)
    local starter,igniter,burning=on(flags,8),on(flags,16),on(flags,32)
    -- Seed silently on hot spawn, view entry or recovery of the audio feed.
    if prev and prev~=flags then
        if starter~=on(prev,8) then strike(s.StarterRelay,starter and 1 or .78,(starter and .7 or .42)*CABIN_ENGINE_GAIN) end
        if burning and not on(prev,32) then strike(s.LightOff,1,.8*CABIN_ENGINE_GAIN) end
    end

    self:controlSound(s.Inverter,1,inverter and .19 or 0)
    self:controlSound(s.Pump,starter and .95 or 1,pump and .32 or 0)
    self:controlSound(s.Igniter,1,igniter and .24 or 0,CABIN_ENGINE_GAIN)
    -- Motoring follows the contactor even with flat or falling N1. The
    -- gas producer continues to turn after release and during an abort.
    local n=math.min(1.2,core)
    local assist=1-math.min(1,math.max(0,(n-.18)/.4))
    self:controlSound(s.StarterMotor,.28+math.min(1.65,6*n),starter and (.16+.75*assist) or 0,CABIN_ENGINE_GAIN)
    -- Build through starter release to idle, independent of elapsed time.
    local spool=math.max(0,math.min(1,(n-.12)/.52))
    local corePitch=math.min(n,.44)/.32 + .75*math.max(0,n-.44)
    local coreGain=(.7+.29*spool)*math.min(1,n/.07)
    -- Bring the lower tone forward after the upper sweep ends. Follow N1
    -- through release and coast-down so a switch change cannot step the gain.
    local rise=math.max(0,math.min(1,(n-.20)/.38))
    local turbine=rise*rise*(3-2*rise)
    self:controlSound(s.CoreWhine,corePitch,coreGain,.5*CABIN_ENGINE_GAIN*(1+(CORE_TRIM-1)*turbine))
    -- The upper order reaches 2.2 kHz at light-off. Fade it out before
    -- it can become a sustained 9 kHz tone at operating speed.
    local fade=math.max(0,math.min(1,(.20-n)/.08))
    self:controlSound(s.CoreSweep,corePitch,starter and coreGain*fade*fade*(3-2*fade) or 0,CABIN_ENGINE_GAIN)
    self:controlSound(s.Burn,.8+.6*n,burning and (.57+.43*math.min(1,n/.4)) or 0,CABIN_ENGINE_GAIN)

    -- Losing combustion removes the rumble immediately. Keep the already
    -- spinning machinery audible without inventing a catch on a dry crank.
    local nr=math.min(1.2,rotor)
    local flow=.9*spool^.8 + .1*math.max(0,math.min(1,(n-.64)/.24))
    local rotation=math.max(0,math.min(1,(nr-.10)/.90))
    local drive=rotation*spool
    local pitch=.34+.66*nr
    local level=spool*math.min(1,nr/.35)*(.70+.30*math.min(1,nr))
    -- Lower gear harmonics build with rotor speed. The accessory train
    -- follows the gas producer, independently of the starter contactor.
    local meshPitch=nr
    local mesh=spool*math.min(1,rotation*1.8)
    local accessoryPitch=math.min(1.2,n/.64)
    local accessory=.36*spool
    if burning or starter or (n<=.02 and nr<=.10) then
        self.coast=nil
    elseif prev and on(prev,32) and spool>0 then
        self.coast={core=n, pitch=pitch, level=level, nr=nr, mesh=mesh, spool=spool,
                    accessoryPitch=accessoryPitch, accessory=accessory}
    end
    if self.coast then
        -- After freewheeling, Nr still sets gearbox pitch but no longer
        -- describes the power turbine. Estimate its rundown from falling
        -- N1 relative to cutoff. The exponent approximates the FM's
        -- normalized N2 decay; the sounder has no direct N2 channel.
        local remaining=math.max(0,math.min(1,(n-.07)/(self.coast.core-.07)))
        pitch=self.coast.pitch*remaining^.43
        level=self.coast.level*remaining^.65
        flow=flow*.70
        -- Let the sharp upper bands fall away first. Lower mechanical
        -- harmonics descend more slowly, with quiet rotor-side gearing
        -- still audible after the core stops. These are acoustic curves.
        local residual=math.max(0,math.min(1,(n-.02)/(self.coast.core-.02)))
        accessoryPitch=self.coast.accessoryPitch*residual^1.45
        accessory=self.coast.accessory*residual*(1+3*(1-residual))
        meshPitch=math.min(nr,self.coast.nr*residual^.30)
        mesh=self.coast.mesh*residual^.48*math.min(1,nr/.20)
        drive=rotation*(.52*self.coast.spool+.28*spool)
    elseif not burning then
        flow,drive,level,mesh,accessory=0,0,0,0,0
    end
    self:controlSound(s.GasFlow,.55+.7*n,flow,CABIN_ENGINE_GAIN+(RUN_GAIN-CABIN_ENGINE_GAIN)*turbine)
    self:controlSound(s.DriveWhine,nr,drive,CABIN_ENGINE_GAIN)
    self:controlSound(s.Turbine,pitch,level,RUN_GAIN)
    self:controlSound(s.GearMesh,meshPitch,mesh,RUN_GAIN)
    self:controlSound(s.Accessory,accessoryPitch,accessory,CABIN_ENGINE_GAIN)
end

function engine:controlSound(source, pitch, gain, groupGain)
    if source == nil then return end
    if gain < 0.01 then
        ED_AudioAPI.stopSource(source)
        return
    end
    ED_AudioAPI.setSourcePitch(source, math.max(0.05, pitch))
    -- Apply the group gain after the stop threshold to preserve onset timing.
    ED_AudioAPI.setSourceGain(source, gain * (groupGain or 1))
    if not ED_AudioAPI.isSourcePlaying(source) then
        ED_AudioAPI.playSourceLooped(source)
    end
end

function engine:controlBuffetSound(source, pitch, level, gain, enabled)
    if source == nil then return end
    local playing=ED_AudioAPI.isSourcePlaying(source)
    if not enabled or level<.005 then ED_AudioAPI.stopSource(source)
    elseif playing or level>.015 then
        ED_AudioAPI.setSourcePitch(source,pitch)
        ED_AudioAPI.setSourceGain(source,level*gain)
        if not playing then ED_AudioAPI.playSourceLooped(source) end
    end
end

function engine:startupGain(core)
    -- Missing/invalid samples must not masquerade as a stopped engine and
    -- rearm the startup sound. No torque/pressure or cockpit API is involved.
    if type(core)~='number' or core~=core or core<0 or core==math.huge then return 0 end
    local previous = self.startPreviousCore
    self.startPreviousCore = core
    if core >= START_RUNNING_RPM then
        self.startPhase = 'running'
    elseif core <= START_STOPPED_RPM then
        self.startPhase = 'ready'
    elseif self.startPhase~='running' and self.startPhase~='inhibited' then
        if previous and core < previous then
            -- Aborted starts / shutdown are not another spool-up. Wait for
            -- the core to stop before allowing a fresh start attempt.
            self.startPhase = 'inhibited'
        elseif previous and core > previous then
            self.startPhase = 'starting'
        end
    end
    if self.startPhase~='starting' then return 0 end
    local fade = math.min(1, math.max(0, (core - START_FADE_RPM) / (START_RUNNING_RPM - START_FADE_RPM)))
    return math.min(1, core / 0.25) * (1 - fade)
end

function engine:update(coreRPM, fanRPM, turbPower, thrust, flame, vTrue)
    local core = math.max(0, coreRPM or 0)
    local rotor = math.max(0, fanRPM or 0)
    -- The EFM exports N1 as core-related RPM and main-rotor speed as
    -- engine-related RPM. DCS's mapping to these sounder parameters is not
    -- independently verified here; don't assume fanRPM is geared N2.
    local rotorGain = math.min(1.2, math.sqrt(rotor))
    -- Blade slap emerges in translational flight and remains absent in hover.
    local speed = type(vTrue)=='number' and vTrue==vTrue and math.abs(vTrue)<10000 and math.abs(vTrue) or 0
    local slapMix = math.min(1.0, math.max(0.0, (speed - 20.0) / 40.0))
	local washMix = math.min(1.0, math.max(0.0, (speed - 12.0) / 43.0))
    -- Track the exterior start phase even inside, so switching views after
    -- shutdown or an abort cannot rearm the legacy startup loop.
    local startGain = self:startupGain(coreRPM)
    local cyclic,regime,valid,flags=decodeCarrier(thrust)
    if self.inCockpit then
        self:updateCabin(flags,core,rotor)
    else
        local running = math.min(1, math.max(0, (core - 0.45) / 0.30))
        local engineGain = math.min(1.2, core) * running
        self:controlSound(self.exterior.engine_l, core * SOUND_LAYERS.engine_l.pitch, engineGain * SOUND_LAYERS.engine_l.gain)
        self:controlSound(self.exterior.engine_r, core * SOUND_LAYERS.engine_r.pitch, engineGain * SOUND_LAYERS.engine_r.gain)
        self:controlSound(self.exterior.turbine_l, core * SOUND_LAYERS.turbine_l.pitch, engineGain * SOUND_LAYERS.turbine_l.gain)
        self:controlSound(self.exterior.turbine_r, core * SOUND_LAYERS.turbine_r.pitch, engineGain * SOUND_LAYERS.turbine_r.gain)
        self:controlSound(self.exterior.start, (START_PITCH_BASE + START_PITCH_RPM_MULT * core) * SOUND_LAYERS.start.pitch, startGain * SOUND_LAYERS.start.gain)
    end

    self:controlSound(self.exterior.rotor, rotor * SOUND_LAYERS.rotor.pitch, rotorGain * SOUND_LAYERS.rotor.gain)
    self:controlSound(self.exterior.thump, rotor * SOUND_LAYERS.thump.pitch, rotorGain * SOUND_LAYERS.thump.gain)
    self:controlSound(self.exterior.slap, rotor * SOUND_LAYERS.slap.pitch, rotorGain * slapMix * SOUND_LAYERS.slap.gain)
    self:controlSound(self.exterior.wash, rotor * SOUND_LAYERS.wash.pitch, rotorGain * washMix * SOUND_LAYERS.wash.gain)
    self:controlSound(self.exterior.whistle, rotor * SOUND_LAYERS.whistle.pitch, rotorGain * SOUND_LAYERS.whistle.gain)
    local buffetPitch=math.max(.5,math.min(1.3,rotor))
    -- Preserve start/stop hysteresis; no per-update layer-table allocations.
    self:controlBuffetSound(self.exterior.cyclic_buffet,buffetPitch * SOUND_LAYERS.cyclic_buffet.pitch,cyclic,SOUND_LAYERS.cyclic_buffet.gain,valid and rotor>=.1)
    self:controlBuffetSound(self.exterior.regime_buffet,buffetPitch * SOUND_LAYERS.regime_buffet.pitch,regime,SOUND_LAYERS.regime_buffet.gain,valid and rotor>=.1)
end
