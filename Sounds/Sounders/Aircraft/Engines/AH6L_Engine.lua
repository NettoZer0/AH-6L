dofile("AH6L_SoundTools.lua")

-- World rotor layers and the fallback for aircraft without engine state.
local SOUND_LAYERS = {
    thump         = {gain = 1.5,    pitch = 1.0},
    tail          = {gain = 1.45,   pitch = 1.0}, -- 94.6 passes/s at nominal Nr.
    engine_l      = {gain = 1.25,   pitch = 1.0}, -- EngineTV3117InL.
    engine_r      = {gain = 1.25,   pitch = 1.0}, -- EngineTV3117InR.
    turbine_l     = {gain = 2.0,    pitch = 1.0}, -- EngineTV3117L.
    turbine_r     = {gain = 2.0,    pitch = 1.0}, -- EngineTV3117R.
    start         = {gain = 4.0,    pitch = 1.0},
    wash          = {gain = 2.7,    pitch = 1.0},
    whistle       = {gain = 0.1,    pitch = 1.15},
}
local cabinBuffet = {"CabinBuffetRumble","CabinBuffetDisc","CabinBuffetThump","CabinBuffetSlap"}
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
    local packet=math.floor(value*16777216+.5)
    local word=math.floor(packet/2)
    local tag, data=math.floor(word/1048576),word%1048576
    if tag==7 or tag==6 then
        if packet%2==1 then
            local a,b=(data%32)/31,(math.floor(data/32)%32)/31
            local blade=math.floor(data/1024)%16
            return a*a,b*b,true,math.floor(data/16384),tag==6,blade
        end
        -- Earlier cabin packets use two seven-bit levels at half the resolution
        -- of the float32 transport, so their last bit is always clear.
        local a,b=(data%128)/127,(math.floor(data/128)%128)/127
        return a*a,b*b,true,math.floor(data/16384),tag==6
    elseif tag==5 then -- buffet-only FM
        return (data%1024)/1023,math.floor(data/1024)/1023,true
    end
    return 0,0,false
end

engine = {number = 0}

function engine:new()
    local o = {exterior = {}, airborne = {}, cockpit = {}, cabinEngine = {}}
    setmetatable(o, self)
    self.__index = self
    return o
end

function engine:initNames()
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

-- Each reflected loop has the same length and pitch as its direct sound.
local reflections = {
    CoreWhine="CoreWhineScatter", Burn="BurnScatter",
    GasFlow="GasFlowScatter", Turbine="TurbineScatter",
}
local function createEngineSources(bank,host)
    for name,reflection in pairs(reflections) do
        bank[name] = ED_AudioAPI.createSource(host,"AH6L_"..name)
        bank[reflection] = ED_AudioAPI.createSource(host,"AH6L_"..reflection)
    end
    for _,name in ipairs({"StarterMotor","CoreSweep","LightOff"}) do
        bank[name] = ED_AudioAPI.createSource(host,"AH6L_"..name)
    end
end

function engine:createSounds(host)
    -- World loops continue across cockpit and exterior camera changes.
    createEngineSources(self.airborne,host)
    self.exterior.thump = ED_AudioAPI.createSource(host, self.thump_cpt_name)
    self.exterior.disc = ED_AudioAPI.createSource(host,"AH6L_ForwardDisc")
    self.exterior.tail = ED_AudioAPI.createSource(host,"AH6L_TailRotor")
    self.exterior.engine_l = ED_AudioAPI.createSource(host, self.engine_l_cpt_name)
    self.exterior.engine_r = ED_AudioAPI.createSource(host, self.engine_r_cpt_name)
    self.exterior.slap = ED_AudioAPI.createSource(host, self.slap_cpt_name)
    self.exterior.wash = ED_AudioAPI.createSource(host, self.wash_cpt_name)
    self.exterior.whistle = ED_AudioAPI.createSource(host, self.whistle_cpt_name)
    self.exterior.BuffetHub = ED_AudioAPI.createSource(host,"AH6L_BuffetHub")
    self.exterior.BuffetSlap = ED_AudioAPI.createSource(host,"AH6L_BuffetSlap")
    self.exterior.turbine_l = ED_AudioAPI.createSource(host, self.engine_name)
    self.exterior.turbine_r = ED_AudioAPI.createSource(host, self.engine_r_name)
    self.exterior.start = ED_AudioAPI.createSource(host, self.start_name)
end

function engine:stopLegacy()
    for _,key in ipairs({"start","engine_l","engine_r","turbine_l","turbine_r"}) do
        local source = self.exterior[key]
        if source then ED_AudioAPI.stopSource(source) end
    end
end

function engine:createSoundsCpt(hostCpt,host2D)
    self.inCockpit = true
    if not self.hasEngineState then self:stopLegacy() end
    -- This separate cockpit host aligns the engine with the airframe.
    -- Only the fitted-door signal enables playback here.
    self.engineHost=ED_AudioAPI.createHost(ED_AudioAPI.ContextCockpit,"AH6LEngine")
    ED_AudioAPI.setHostPosition(self.engineHost,-.617,-.12116,0)
    createEngineSources(self.cabinEngine,self.engineHost)
    for _,name in ipairs({"Inverter","Pump","StarterRelay","DriveWhine","Accessory"}) do
        self.cockpit[name] = ED_AudioAPI.createSource(hostCpt,"AH6L_"..name)
    end
    -- Distributed vibration through the airframe, independent of head angle.
    self.cockpit.GearMesh = ED_AudioAPI.createSource(host2D,"AH6L_GearMesh")
    for _,name in ipairs({"RotorFrame","OpenRumble","OpenDisc","OpenThump","OpenSlap","OpenWash","OpenTail"}) do
        self.cockpit[name] = ED_AudioAPI.createSource(host2D,"AH6L_"..name)
    end
    for _,name in ipairs(cabinBuffet) do
        self.cockpit[name] = ED_AudioAPI.createSource(host2D,"AH6L_"..name)
    end
end

local function destroyBank(bank)
    for key, source in pairs(bank) do
        ED_AudioAPI.stopSource(source)
        ED_AudioAPI.destroySource(source)
        bank[key] = nil
    end
end

function engine:destroySoundsCpt()
    self.inCockpit = false
    self.reinforced = false
    destroyBank(self.cockpit)
    destroyBank(self.cabinEngine)
    if self.engineHost then
        ED_AudioAPI.destroyHost(self.engineHost)
        self.engineHost=nil
    end
end

function engine:DBGstop()
    self.engineFlags,self.coast = nil,nil
    self.cyclicActive,self.regimeActive = false,false
    for _, sources in ipairs({self.exterior, self.airborne, self.cockpit, self.cabinEngine}) do
        for _, source in pairs(sources) do
            ED_AudioAPI.stopSource(source)
        end
    end
end

local function on(flags,bit)
    return math.floor(flags/bit)%2==1
end

-- Apply the mix trims after the stop threshold. Never compensate
-- for user volume sliders or apply another filter for fitted doors.
local ENGINE_GAIN = 10^(9/20)
local AIRBORNE_TRIM = .96
local EXHAUST_TRIM = .89
local ROTOR_TRIM = .91
-- The new hub and load accent carry the same .89 PCM trim. Their world
-- SDEF gains are 1.65 and 1.2 respectively. Keep both below 3 at overspeed.
local HUB_TRIM = ROTOR_TRIM*.93/.89
local SLAP_TRIM = HUB_TRIM*1.65/1.2
-- Keep the local machinery below the open-air mix even when the canopy
-- attenuates the world sources. The centred gear loop needs its own trim.
local MECHANICAL_TRIM = .50
local STRUCTURE_TRIM = .18
-- The core sample carries a factor of two so the live gain stays below
-- 3 even at full spool. Compensate at low speed to keep the cranking mix.
local CORE_TRIM = 10^(6/20)
local RUN_GAIN = 2.94
local MAX_LIVE_GAIN = 2.95
-- Leave room for DCS weapon audio at the crew seats. The listener hears
-- both world and local loops, so trim them together after the limiter.
local COCKPIT_MACHINERY_GAIN = 10^(-6/20)
local COCKPIT_TURBINE_GAIN = 10^(-3/20)

local function strike(source,pitch,gain)
    if not source then return end
    ED_AudioAPI.stopSource(source)
    ED_AudioAPI.setSourcePitch(source,pitch)
    ED_AudioAPI.setSourceGain(source,gain)
    ED_AudioAPI.playSourceOnce(source)
end

function engine:controlEnginePair(name,pitch,level,trim)
    local reflection=reflections[name]
    -- Soften the power turbine and its reflection on both cabin paths.
    if self.inCockpit and name=="Turbine" then trim=trim*COCKPIT_TURBINE_GAIN end
    local direct,bounce=trim*.91,trim*.83
    self:controlSound(self.airborne[name],pitch,level,direct*.93)
    self:controlSound(self.airborne[reflection],pitch,level,bounce*.96)
    if self.reinforced then
        self:controlSound(self.cabinEngine[name],pitch,level,direct*.86)
        self:controlSound(self.cabinEngine[reflection],pitch,level,bounce*.91)
    end
end

-- The starter and sweep have no reflected loops. Keep their world level
-- independent of door fit and let some of the motor carry through the cabin.
function engine:controlStarter(name,pitch,level)
    local trim=ENGINE_GAIN*AIRBORNE_TRIM
    self:controlSound(self.airborne[name],pitch,level,trim)
    if self.reinforced then
        self:controlSound(self.cabinEngine[name],pitch,level,trim*.72)
    end
end

function engine:updateEngine(flags,core,rotor,doorsFitted)
    local air,s,prev=self.airborne,self.cockpit,self.engineFlags
    self.engineFlags=flags
    local reinforce=self.inCockpit and doorsFitted
    if self.reinforced and not reinforce then
        for _,source in pairs(self.cabinEngine) do ED_AudioAPI.stopSource(source) end
    end
    self.reinforced=reinforce
    if not prev or not flags then self.coast=nil end
    if not flags then
        if prev then
            for _,source in pairs(air) do ED_AudioAPI.stopSource(source) end
            for _,source in pairs(s) do ED_AudioAPI.stopSource(source) end
        end
        return
    end
    -- SwitchClicks.lua owns the contactor, toggles and both exciter sounds.
    local inverter,pump=on(flags,2),on(flags,4)
    local starter,burning=on(flags,8),on(flags,32)
    -- Seed silently on hot spawn or recovery. Camera changes do not reset
    -- combustion edges, starter state or the freewheeling tail.
    if prev and prev~=flags then
        if starter~=on(prev,8) then strike(s.StarterRelay,starter and 1 or .78,(starter and .7 or .42)*ENGINE_GAIN) end
        if burning and not on(prev,32) then
            local gain=.8*ENGINE_GAIN*AIRBORNE_TRIM
            strike(air.LightOff,1,gain)
            if reinforce then strike(self.cabinEngine.LightOff,1,gain*.82) end
        elseif not burning and on(prev,32) then
            -- An aborted catch must cut short the combustion swell.
            ED_AudioAPI.stopSource(air.LightOff)
            if reinforce then ED_AudioAPI.stopSource(self.cabinEngine.LightOff) end
        end
    end

    self:controlSound(s.Inverter,1,inverter and .19 or 0)
    self:controlSound(s.Pump,starter and .95 or 1,pump and .32 or 0)
    -- Motoring follows the contactor even with flat or falling N1. The
    -- gas producer continues to turn after release and during an abort.
    local n=math.min(1.2,core)
    local assist=1-math.min(1,math.max(0,(n-.18)/.4))
    self:controlStarter("StarterMotor",.28+math.min(1.65,6*n),starter and (.16+.75*assist) or 0)
    -- Build through starter release to idle, independent of elapsed time.
    local spool=math.max(0,math.min(1,(n-.12)/.52))
    local corePitch=math.min(n,.44)/.32 + .75*math.max(0,n-.44)
    local coreGain=(.7+.29*spool)*math.min(1,n/.07)
    -- Bring the lower tone forward after the upper sweep ends. Follow N1
    -- through release and coast-down so a switch change cannot step the gain.
    local rise=math.max(0,math.min(1,(n-.20)/.38))
    local turbine=rise*rise*(3-2*rise)
    self:controlEnginePair("CoreWhine",corePitch,coreGain,.5*ENGINE_GAIN*AIRBORNE_TRIM*(1+(CORE_TRIM-1)*turbine))
    -- The upper order reaches 2.2 kHz at light-off. Fade it out before
    -- it can become a sustained 9 kHz tone at operating speed.
    local fade=math.max(0,math.min(1,(.20-n)/.08))
    self:controlStarter("CoreSweep",corePitch,starter and coreGain*fade*fade*(3-2*fade) or 0)
    self:controlEnginePair("Burn",.8+.6*n,burning and (.57+.43*math.min(1,n/.4)) or 0,ENGINE_GAIN*AIRBORNE_TRIM)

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
    self:controlEnginePair("GasFlow",.55+.7*n,flow,(ENGINE_GAIN+(RUN_GAIN-ENGINE_GAIN)*turbine)*EXHAUST_TRIM)
    self:controlEnginePair("Turbine",pitch,level,RUN_GAIN*AIRBORNE_TRIM)
    self:controlSound(s.DriveWhine,nr,drive,ENGINE_GAIN*MECHANICAL_TRIM)
    self:controlSound(s.GearMesh,meshPitch,mesh,RUN_GAIN*STRUCTURE_TRIM)
    self:controlSound(s.Accessory,accessoryPitch,accessory,ENGINE_GAIN*MECHANICAL_TRIM)
end

function engine:controlSound(source, pitch, gain, groupGain)
    if source == nil then return end
    if gain < 0.01 then
        ED_AudioAPI.stopSource(source)
        return
    end
    ED_AudioAPI.setSourcePitch(source, math.max(0.05, pitch))
    -- Apply the group gain after the stop threshold to preserve onset timing.
    local level = math.min(MAX_LIVE_GAIN, gain * (groupGain or 1))
    local s = self.cockpit
    if self.inCockpit and source ~= s.Inverter and source ~= s.Pump then
        level = level * COCKPIT_MACHINERY_GAIN
    end
    ED_AudioAPI.setSourceGain(source, level)
    if not ED_AudioAPI.isSourcePlaying(source) then
        ED_AudioAPI.playSourceLooped(source)
    end
end

-- Keep independent hysteresis for rapid cyclic and the FM's combined
-- VRS/horizontal-tail cue. A handoff must not double or restart the slap.
local function buffetActive(active,level)
    return level>.015 or (active and level>=.005)
end

function engine:updateBuffet(nr,valid,cyclic,regime)
    local enabled=valid and nr>=.1
    self.cyclicActive=enabled and buffetActive(self.cyclicActive,cyclic)
    self.regimeActive=enabled and buffetActive(self.regimeActive,regime)
    return math.min(MAX_LIVE_GAIN,math.max(self.cyclicActive and 5*cyclic or 0,
                                            self.regimeActive and 5.1*regime or 0))
end

-- Reuse the full-load rotor at the hub's pitch and start time. Separate
-- sources give the extra level room below the live gain ceiling. Because
-- the waves add in phase, solve extra^2 + 2*shared*extra = target^2.
-- The coefficients below use K-weighted levels and projections onto the
-- full-load waveform over one loop at nominal Nr.
local function buffetGain(target,shared)
    if target==0 then return 0 end
    return math.sqrt(shared*shared+target*target)-shared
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

-- Target +14 dB of airborne rotor at the open seat. World and cabin
-- playheads can differ on cockpit entry. Subtract the existing world
-- contribution in power, then account for the measured seat response
-- and the individual PCM scales. This is a provisional listening target.
local OPEN_AIR = math.sqrt(10^(14/10)-1)*1.05
local OPEN_MAIN = OPEN_AIR/1.80
local OPEN_WASH = OPEN_AIR*2.7/(1.5*.93*1.65*3.5)
local OPEN_TAIL = OPEN_AIR*.67*1.45*.9/(1.5*.93*1.65*.77)

function engine:updateCabinRotor(fitted,nr,pitch,thump,slap,wash,tail,buffet)
    local s=self.cockpit
    -- Let light-off and the starter lead the run-up. Keep a single start
    -- threshold with the world hub at run-up, even between accents.
    local rise=math.min(1,math.max(0,(nr-.35)/.61))
    local level=rise*rise*(3-2*rise)
    local trim=math.max(.001,level)/math.max(.01,thump)
    local frame=trim*(fitted and 2.72 or 2.65)
    self:controlSound(s.RotorFrame,pitch,thump,frame)
    local open=fitted and 0 or thump
    -- Give a strong impact up to 1.94 dB of space in the open cockpit.
    -- Leave the engine, tail, frame pulse and world disc untouched.
    local intensity=buffet/MAX_LIVE_GAIN
    local main=trim*OPEN_MAIN*(1-.20*intensity*intensity)
    self:controlSound(s.OpenRumble,pitch,open,main)
    self:controlSound(s.OpenDisc,pitch,open,main)
    self:controlSound(s.OpenThump,pitch,open,main*slap)
    self:controlSound(s.OpenSlap,pitch,open,main*slap)
    local shared=.1292*thump*frame+open*main*(.5764+.4236*slap)
    local extra=buffetGain(1.1972*buffet*(fitted and .38 or 1),shared)
    for _,name in ipairs(cabinBuffet) do
        self:controlSound(s[name],pitch,thump>=.01 and 1 or 0,extra)
    end
    self:controlSound(s.OpenWash,nr,fitted and 0 or level*wash,OPEN_WASH)
    self:controlSound(s.OpenTail,nr,fitted and 0 or level*tail,OPEN_TAIL)
end

function engine:update(coreRPM, fanRPM, turbPower, thrust, flame, vTrue)
    local core = math.max(0, coreRPM or 0)
    local rotor = math.max(0, fanRPM or 0)
    -- The EFM exports N1 as core-related RPM and main-rotor speed as
    -- engine-related RPM. DCS's mapping to these sounder parameters is not
    -- independently verified here; don't assume fanRPM is geared N2.
    local rotorGain = math.min(1.2, math.sqrt(rotor))
    local speed = type(vTrue)=='number' and vTrue==vTrue and math.abs(vTrue)<10000 and math.abs(vTrue) or 0
    local cyclic,regime,valid,flags,doorsFitted,blade=decodeCarrier(thrust)
    if flags then self.tailStopped=blade==15 end
    local travel=math.min(1, speed/55)
    -- Earlier FMs and aircraft without telemetry get a conservative speed curve.
    local emphasis=blade and blade<15 and blade/14 or .38*travel
    local flyingRPM=math.min(1,math.max(0,(rotor-.65)/.25))
    local slapMix=math.max(.001,flyingRPM*emphasis)
    local washMix=flyingRPM*(.83*travel+.17*emphasis)
    -- Once the FM identifies itself, a missing packet must not switch
    -- engines. Zero flags is a valid cold aircraft, not a missing packet.
    if flags and not self.hasEngineState then
        self:stopLegacy()
        self.hasEngineState=true
    end
    if self.hasEngineState then
        self:updateEngine(flags,core,rotor,doorsFitted)
    else
        -- Track the fallback start phase in both views, even when muted.
        local startGain = self:startupGain(coreRPM)
        if not self.inCockpit then
            self:updateLegacy(core,startGain)
        end
    end

    -- Keep the hub and forward disc on one playback schedule. Muting just
    -- one loop can shift its playhead and produce a second blade pulse.
    local bladePitch=rotor*SOUND_LAYERS.thump.pitch
    local thump=rotorGain*SOUND_LAYERS.thump.gain
    self:controlSound(self.exterior.thump,bladePitch,thump,HUB_TRIM)
    self:controlSound(self.exterior.disc,bladePitch,thump,ROTOR_TRIM*.85/.89)
    -- The tail shaft is geared to the main rotor, including freewheel.
    -- Use the real blade rate in the loop, independent of visual anti-aliasing.
    local tailMix=self.tailStopped and 0 or math.min(1,rotor)*(1-.28*travel-.22*emphasis)
    local tailGain=rotorGain*tailMix*SOUND_LAYERS.tail.gain
    self:controlSound(self.exterior.tail,rotor*SOUND_LAYERS.tail.pitch,tailGain,ROTOR_TRIM)
    -- Slap has the hub loop's exact duration and follows its pulse timing.
    -- Keep the same start threshold even when the transient layer is quiet.
    self:controlSound(self.exterior.slap,bladePitch,thump,SLAP_TRIM*slapMix)
    self:controlSound(self.exterior.wash, rotor * SOUND_LAYERS.wash.pitch, rotorGain * washMix * SOUND_LAYERS.wash.gain, ROTOR_TRIM)
    self:controlSound(self.exterior.whistle, rotor * SOUND_LAYERS.whistle.pitch, rotorGain * SOUND_LAYERS.whistle.gain, ROTOR_TRIM)
    local buffet=self:updateBuffet(rotor,valid,cyclic,regime)
    local shared=thump*HUB_TRIM*1.65*(.5734+.4266*slapMix)
    local extra=buffetGain(1.1901*buffet,shared)
    local running=thump>=.01 and 1 or 0
    self:controlSound(self.exterior.BuffetHub,bladePitch,running,extra)
    self:controlSound(self.exterior.BuffetSlap,bladePitch,running,extra)
    if self.inCockpit and flags then
        self:updateCabinRotor(doorsFitted,rotor,bladePitch,thump,slapMix,washMix,tailMix,buffet)
    end
end

function engine:updateLegacy(core,startGain)
    local running = math.min(1, math.max(0, (core - 0.45) / 0.30))
    local engineGain = math.min(1.2, core) * running
    self:controlSound(self.exterior.engine_l, core * SOUND_LAYERS.engine_l.pitch, engineGain * SOUND_LAYERS.engine_l.gain)
    self:controlSound(self.exterior.engine_r, core * SOUND_LAYERS.engine_r.pitch, engineGain * SOUND_LAYERS.engine_r.gain)
    self:controlSound(self.exterior.turbine_l, core * SOUND_LAYERS.turbine_l.pitch, engineGain * SOUND_LAYERS.turbine_l.gain)
    self:controlSound(self.exterior.turbine_r, core * SOUND_LAYERS.turbine_r.pitch, engineGain * SOUND_LAYERS.turbine_r.gain)
    self:controlSound(self.exterior.start, (START_PITCH_BASE + START_PITCH_RPM_MULT * core) * SOUND_LAYERS.start.pitch, startGain * SOUND_LAYERS.start.gain)
end
