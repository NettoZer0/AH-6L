dofile("AH6L_SoundTools.lua")

-- World rotor layers.
local SOUND_LAYERS = {
    thump         = {gain = 1.5,    pitch = 1.0},
    tail          = {gain = 1.45,   pitch = 1.0}, -- 94.6 passes/s at nominal Nr.
    wash          = {gain = 2.7,    pitch = 1.0},
    whistle       = {gain = 0.1,    pitch = 1.15},
}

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
    local o = {exterior = {}, distant = {}, airborne = {}, cockpit = {}, cabinEngine = {}}
    setmetatable(o, self)
    self.__index = self
    return o
end

function engine:init(number, host)
    self.number = number
    self:createSounds(host)
end

-- Each reflected loop has the same length and pitch as its direct sound.
local reflections = {
    CoreWhine="CoreWhineScatter", Burn="BurnScatter",
    Turbine="TurbineScatter",
}
local cabinReflections = {CoreWhine=true, Turbine=true}
local function createEngineSources(bank,host,world)
    for name,reflection in pairs(reflections) do
        bank[name] = ED_AudioAPI.createSource(host,"AH6L_"..name)
        if world or cabinReflections[name] then
            bank[reflection] = ED_AudioAPI.createSource(host,"AH6L_"..reflection)
        end
    end
    for _,name in ipairs({"StarterMotor","CoreSweep","LightOff","Flame"}) do
        bank[name] = ED_AudioAPI.createSource(host,"AH6L_"..name)
    end
end

function engine:createSounds(host)
    -- World loops continue across cockpit and exterior camera changes.
    -- The combustion reflection excludes both seats by distance.
    createEngineSources(self.airborne,host,true)
    for _,name in ipairs({"CoreWhine","Burn","Flame","Turbine","StarterMotor","CoreSweep","LightOff"}) do
        self.airborne["Far"..name] = ED_AudioAPI.createSource(host,"AH6L_Far"..name)
    end
    self.airborne.Exhaust = ED_AudioAPI.createSource(host,"AH6L_Exhaust")
    local function rotor(key,name)
        self.exterior[key] = ED_AudioAPI.createSource(host,"AH6L_"..name)
        self.distant[key] = ED_AudioAPI.createSource(host,"AH6L_Far"..name)
    end
    rotor("thump","RotorThumpInt")
    self.exterior.disc = ED_AudioAPI.createSource(host,"AH6L_ForwardDisc")
    rotor("tail","TailRotor")
    rotor("slap","RotorSlapInt")
    rotor("wash","BladeWashInt")
    rotor("whistle","RotorWhistleInt")
    rotor("BuffetHub","BuffetHub")
    rotor("BuffetSlap","BuffetSlap")
end

local openBlades = {"OpenRotor","OpenImpact","OpenUpper"}
local closedBlades = {"RotorFrame","ClosedImpact"}

function engine:createSoundsCpt(hostCpt,host2D)
    self.inCockpit = true
    if not self.hasEngineState then
        for _,source in pairs(self.airborne) do ED_AudioAPI.stopSource(source) end
    end
    -- This separate cockpit host aligns the engine with the airframe.
    -- Only the fitted-door signal enables playback here.
    self.engineHost=ED_AudioAPI.createHost(ED_AudioAPI.ContextCockpit,"AH6LEngine")
    ED_AudioAPI.setHostPosition(self.engineHost,-.617,-.12116,0)
    createEngineSources(self.cabinEngine,self.engineHost,false)
    for _,name in ipairs({"Inverter","Pump","StarterRelay","DriveWhine","Accessory"}) do
        self.cockpit[name] = ED_AudioAPI.createSource(hostCpt,"AH6L_"..name)
    end
    -- Distributed vibration through the airframe, independent of head angle.
    self.cockpit.GearMesh = ED_AudioAPI.createSource(host2D,"AH6L_GearMesh")
    for _,group in ipairs({openBlades,closedBlades,{"OpenBass","OpenWash","OpenTail"}}) do
        for _,name in ipairs(group) do
            self.cockpit[name] = ED_AudioAPI.createSource(host2D,"AH6L_"..name)
        end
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
    self.cabinBeat = nil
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
    for _, sources in ipairs({self.exterior, self.distant, self.airborne, self.cockpit, self.cabinEngine}) do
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
-- The world mix is the same for all aircraft. A cockpit host only adds
-- local sounds; it can remain alive while the camera follows another unit.
-- Emitters silent at both seats carry the difference outside the aircraft.
local WORLD_GAIN = 10^(-6/20)
local SEAT_GAIN = 10^(-5/20)
local TURBINE_GAIN = 10^(-3/20)

local function strike(source,pitch,gain)
    if not source then return end
    ED_AudioAPI.stopSource(source)
    ED_AudioAPI.setSourcePitch(source,pitch)
    ED_AudioAPI.setSourceGain(source,gain)
    ED_AudioAPI.playSourceOnce(source)
end

-- Both parts of a loop must use the original stop threshold and pitch.
local function loop(source,pitch,gain,level)
    if not source then return end
    if gain < .01 then
        ED_AudioAPI.stopSource(source)
        return
    end
    ED_AudioAPI.setSourcePitch(source,math.max(.05,pitch))
    ED_AudioAPI.setSourceGain(source,math.min(MAX_LIVE_GAIN,level))
    if not ED_AudioAPI.isSourcePlaying(source) then
        ED_AudioAPI.playSourceLooped(source)
    end
end

function engine:controlSound(source,pitch,gain,groupGain)
    if not source then return 0 end
    local level=math.min(MAX_LIVE_GAIN,gain*(groupGain or 1))
    local seat=level
    if source~=self.cockpit.Inverter and source~=self.cockpit.Pump then
        level=level*WORLD_GAIN
        seat=source==self.airborne.Exhaust and level or level*SEAT_GAIN
    end
    loop(source,pitch,gain,seat)
    return level-seat
end

function engine:controlAirborne(name,pitch,gain,trim)
    local difference=self:controlSound(self.airborne[name],pitch,gain,trim)
    loop(self.airborne["Far"..name],pitch,gain,difference)
end

function engine:controlEngineLoop(name,pitch,level,trim)
    local reflection=reflections[name]
    if name=="Turbine" then trim=trim*TURBINE_GAIN end
    local direct,bounce=trim*.91,trim*.83
    self:controlAirborne(name,pitch,level,direct*.93)
    if reflection then self:controlSound(self.airborne[reflection],pitch,level,bounce*.96) end
    if self.reinforced then
        self:controlSound(self.cabinEngine[name],pitch,level,direct*.86)
        if reflection and self.cabinEngine[reflection] then
            self:controlSound(self.cabinEngine[reflection],pitch,level,bounce*.91)
        end
    end
end

-- The starter and sweep have no reflected loops. Keep their world level
-- independent of door fit and let some of the motor carry through the cabin.
function engine:controlStarter(name,pitch,level)
    local trim=ENGINE_GAIN*AIRBORNE_TRIM
    self:controlAirborne(name,pitch,level,trim)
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
    -- Some exterior instances never supply a tagged FM packet. Keep the
    -- estimated state out of engineFlags so pickup cannot invent an edge.
    local estimate=not self.hasEngineState and not self.inCockpit
    if not flags and not estimate then
        if prev then
            for _,source in pairs(air) do ED_AudioAPI.stopSource(source) end
            for _,source in pairs(s) do ED_AudioAPI.stopSource(source) end
        end
        return
    end
    flags=flags or 0
    -- SwitchClicks.lua owns the contactor, toggles and shared exciter.
    local inverter,pump=on(flags,2),on(flags,4)
    local starter,burning=on(flags,8),on(flags,32)
    -- Seed silently on hot spawn or recovery. Camera changes do not reset
    -- combustion edges, starter state or the freewheeling tail.
    if prev and prev~=flags then
        if starter~=on(prev,8) then strike(s.StarterRelay,starter and 1 or .78,(starter and .7 or .42)*ENGINE_GAIN) end
        if burning and not on(prev,32) then
            local gain=.8*ENGINE_GAIN*AIRBORNE_TRIM
            local direct=gain*SEAT_GAIN
            strike(air.LightOff,1,direct)
            strike(air.FarLightOff,1,gain-direct)
            if reinforce then strike(self.cabinEngine.LightOff,1,direct*.82) end
        elseif not burning and on(prev,32) then
            -- An aborted catch must cut short the combustion swell.
            ED_AudioAPI.stopSource(air.LightOff)
            ED_AudioAPI.stopSource(air.FarLightOff)
            if reinforce then ED_AudioAPI.stopSource(self.cabinEngine.LightOff) end
        end
    end

    self:controlSound(s.Inverter,1,inverter and .19 or 0)
    self:controlSound(s.Pump,starter and .95 or 1,pump and .32 or 0)
    -- Motoring follows the contactor even with flat or falling N1. The
    -- gas producer continues to turn after release and during an abort.
    local n=math.min(1.2,core)
    local running=burning and 1 or 0
    if estimate then running=math.max(0,math.min(1,(n-.45)/.19)) end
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
    self:controlEngineLoop("CoreWhine",corePitch,coreGain,.5*ENGINE_GAIN*AIRBORNE_TRIM*(1+(CORE_TRIM-1)*turbine))
    -- The upper order reaches 2.2 kHz at light-off. Fade it out before
    -- it can become a sustained 9 kHz tone at operating speed.
    local fade=math.max(0,math.min(1,(.20-n)/.08))
    self:controlStarter("CoreSweep",corePitch,starter and coreGain*fade*fade*(3-2*fade) or 0)
    self:controlEngineLoop("Burn",.8+.6*n,running*(.57+.43*math.min(1,n/.4)),ENGINE_GAIN*AIRBORNE_TRIM)

    -- Losing combustion removes the rumble immediately. Keep the already
    -- spinning machinery audible without inventing a catch on a dry crank.
    local nr=math.min(1.2,rotor)
    -- Bring up the sustained flame as the middle of light-off recedes on a
    -- normal start. Follow N1 so a hot start needs no timer or replay.
    local blend=math.max(0,math.min(1,(n-.19)/.06))
    -- Keep some level change available above idle through 100% N1.
    local power=math.max(0,math.min(1,(n-.64)/.36))
    local flow=.63*blend*blend*(3-2*blend)+.19*spool^.8+.18*power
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
        flow,level=flow*running,level*running
        drive,mesh,accessory=0,0,0
    end
    -- Separate aft radiation from the sustained flame. The sound definition
    -- handles angle and distance; N1 supplies the rise from idle to power.
    local exhaust=math.max(0,math.min(1,(n-.44)/.46))
    self:controlSound(air.Exhaust,.55+.50*n,running*exhaust,2.55)
    -- Natural pitch at 25% N1, then only a small rise to preserve the low swell.
    self:controlEngineLoop("Flame",.97+.12*n,flow,(ENGINE_GAIN+(RUN_GAIN-ENGINE_GAIN)*turbine)*EXHAUST_TRIM)
    self:controlEngineLoop("Turbine",pitch,level,RUN_GAIN*AIRBORNE_TRIM)
    self:controlSound(s.DriveWhine,nr,drive,ENGINE_GAIN*MECHANICAL_TRIM)
    self:controlSound(s.GearMesh,meshPitch,mesh,RUN_GAIN*STRUCTURE_TRIM)
    self:controlSound(s.Accessory,accessoryPitch,accessory,ENGINE_GAIN*MECHANICAL_TRIM)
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

-- Reuse the full-load rotor. For in-phase reinforcement solve
-- extra^2 + 2*shared*extra = target^2.
-- The coefficients below use K-weighted levels and projections onto the
-- full-load waveform over one loop at nominal Nr.
local function buffetGain(target,shared)
    if target==0 then return 0 end
    return math.sqrt(shared*shared+target*target)-shared
end

-- Original open-seat balance after accounting for the world mix.
local OPEN_AIR = math.sqrt(10^(14/10)-1)*1.05
local OPEN_MAIN = OPEN_AIR/1.80
local OPEN_WASH = OPEN_AIR*2.7/(1.5*.93*1.65*3.5)
local OPEN_TAIL = OPEN_AIR*.67*1.45*.9/(1.5*.93*1.65*.77)

local SEAT = WORLD_GAIN*SEAT_GAIN
local OPEN_BASS_TRIM = .78*10^((4-9)/20)

-- Configure the whole set before starting any voice. Recover a dropped
-- layer with its partners, never by adding a late attack to a running beat.
local function stopBlades(s,group)
    for _,name in ipairs(group) do ED_AudioAPI.stopSource(s[name]) end
end

local function playBlades(s,group,pitch,frame,impact,disc)
    local restart=false
    pitch=math.max(.05,pitch)
    for i,name in ipairs(group) do
        local source=s[name]
        local gain=i==1 and frame or i==2 and impact or disc
        ED_AudioAPI.setSourcePitch(source,pitch)
        ED_AudioAPI.setSourceGain(source,math.min(MAX_LIVE_GAIN,2*SEAT*gain))
        if not ED_AudioAPI.isSourcePlaying(source) then restart=true end
    end
    if restart then
        stopBlades(s,group)
        for _,name in ipairs(group) do ED_AudioAPI.playSourceLooped(s[name]) end
    end
end

function engine:updateCabinRotor(fitted,nr,pitch,thump,slap,wash,tail,buffet)
    local s=self.cockpit
    -- Let light-off and the starter lead the run-up. Gate the local beat
    -- with the hub, never with load or buffet. Stop the other fit first.
    local rise=math.min(1,math.max(0,(nr-.35)/.61))
    local level=rise*rise*(3-2*rise)
    local beat=math.max(.001,level)
    local group=fitted and closedBlades or openBlades
    if self.cabinBeat~=group then
        if self.cabinBeat then stopBlades(s,self.cabinBeat) end
        self.cabinBeat=group
    end
    -- The renderer splits the unloaded frame across the running voices.
    -- All start at equal gain; only the excess above that balance is slap.
    local frame=beat*(fitted and 2.72 or 2.65)
    if thump<.01 then
        stopBlades(s,group)
    elseif fitted then
        local extra=buffetGain(1.1972*.38*buffet,.1292*frame)
        playBlades(s,group,pitch,beat,beat+extra/.60)
    else
        local main=OPEN_MAIN*beat
        local disc=main*(1-.20*(buffet/MAX_LIVE_GAIN)^2)
        local impact=disc*slap
        local shared=.1292*frame+.5764*disc+.4236*impact
        local extra=math.min(MAX_LIVE_GAIN,buffetGain(1.1972*buffet,shared))
        playBlades(s,group,pitch,beat,beat+impact+extra-.001*main,(disc+extra)/OPEN_MAIN)
    end
    loop(s.OpenBass,pitch,fitted and 0 or thump,frame*OPEN_BASS_TRIM*SEAT)
    self:controlSound(s.OpenWash,nr,fitted and 0 or level*wash,OPEN_WASH)
    self:controlSound(s.OpenTail,nr,fitted and 0 or level*tail,OPEN_TAIL)
end

-- Keep the exterior beat 4 dB above the wash and tail trims. The distant
-- SDEFs have 1.8 times the gain of the matching direct sources.
local bladeBoost = {thump=1.85, slap=1.85, BuffetHub=1.85, BuffetSlap=1.85}
function engine:controlRotor(key,pitch,gain,trim)
    local difference=self:controlSound(self.exterior[key],pitch,gain,trim)
    local far=math.min(MAX_LIVE_GAIN,gain*trim*1.2)*WORLD_GAIN
    loop(self.distant[key],pitch,gain,far*(bladeBoost[key] or 1)+difference/1.8)
end

local function rpm(value)
    return type(value)=="number" and value>0 and value<math.huge and value or 0
end

function engine:update(coreRPM, fanRPM, turbPower, thrust, flame, vTrue)
    local core,rotor=rpm(coreRPM),rpm(fanRPM)
    local speed = type(vTrue)=='number' and vTrue==vTrue and math.abs(vTrue)<10000 and math.abs(vTrue) or 0
    -- DCS mirrors ordinary power into both fields for AI and network
    -- aircraft. It can cross every tag range. The EFM carries its packet
    -- on thrust alone, with turbPower zero.
    if thrust==turbPower then thrust=nil end
    local cyclic,regime,valid,flags,doorsFitted,blade=decodeCarrier(thrust)
    if flags then self.tailStopped=blade==15 end
    -- Multiplayer can report a running core with fanRPM fixed at zero.
    -- Estimate Nr only for an exterior instance without an FM feed.
    -- Preserve positive AI RPM, local rotor brake and freewheeling.
    if rotor==0 and not self.inCockpit and not self.hasEngineState and not valid then
        rotor=math.max(0,math.min(1,(core-.45)/.30))
    end
    local rotorGain = math.min(1.2, math.sqrt(rotor))
    local travel=math.min(1, speed/55)
    -- Earlier FMs and aircraft without telemetry get a conservative speed curve.
    local emphasis=blade and blade<15 and blade/14 or .38*travel
    local flyingRPM=math.min(1,math.max(0,(rotor-.65)/.25))
    local slapMix=math.max(.001,flyingRPM*emphasis)
    local washMix=flyingRPM*(.83*travel+.17*emphasis)
    -- A tagged cold aircraft (flags == 0) also retires the RPM estimate.
    if flags then self.hasEngineState=true end
    self:updateEngine(flags,core,rotor,doorsFitted)

    -- Keep the hub and forward disc on one playback schedule. Muting just
    -- one loop can shift its playhead and produce a second blade pulse.
    local bladePitch=rotor*SOUND_LAYERS.thump.pitch
    local thump=rotorGain*SOUND_LAYERS.thump.gain
    self:controlRotor("thump",bladePitch,thump,HUB_TRIM)
    self:controlSound(self.exterior.disc,bladePitch,thump,ROTOR_TRIM*.85/.89)
    -- The tail shaft is geared to the main rotor, including freewheel.
    -- Use the real blade rate in the loop, independent of visual anti-aliasing.
    local tailMix=self.tailStopped and 0 or math.min(1,rotor)*(1-.28*travel-.22*emphasis)
    local tailGain=rotorGain*tailMix*SOUND_LAYERS.tail.gain
    self:controlRotor("tail",rotor*SOUND_LAYERS.tail.pitch,tailGain,ROTOR_TRIM)
    -- Slap has the hub loop's exact duration and follows its pulse timing.
    -- Keep the same start threshold even when the transient layer is quiet.
    self:controlRotor("slap",bladePitch,thump,SLAP_TRIM*slapMix)
    self:controlRotor("wash", rotor * SOUND_LAYERS.wash.pitch, rotorGain * washMix * SOUND_LAYERS.wash.gain, ROTOR_TRIM)
    self:controlRotor("whistle", rotor * SOUND_LAYERS.whistle.pitch, rotorGain * SOUND_LAYERS.whistle.gain, ROTOR_TRIM)
    local buffet=self:updateBuffet(rotor,valid,cyclic,regime)
    local shared=thump*HUB_TRIM*1.65*(.5734+.4266*slapMix)
    local extra=buffetGain(1.1901*buffet,shared)
    local running=thump>=.01 and 1 or 0
    self:controlRotor("BuffetHub",bladePitch,running,extra)
    self:controlRotor("BuffetSlap",bladePitch,running,extra)
    if self.inCockpit and flags then
        self:updateCabinRotor(doorsFitted,rotor,bladePitch,thump,slapMix,washMix,tailMix,buffet)
    end
end
