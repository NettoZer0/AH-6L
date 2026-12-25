-- SPDX-License-Identifier: GPL-3.0-only
-- EFM_HELPER-owned demand transaction and manually latched breakers.
-- Mechanical arguments/local requests are independent of delivered ON states.
local base=LockOn_Options.script_path
local catalogue=dofile(base..'Systems/ElectricalCatalogue.lua')
local panel=dofile(base..'Systems/BreakerPanel.lua')
local groupIndex={}
for i,name in ipairs(catalogue.names)do groupIndex[name]=i end
local installed=dofile(base..'Modern/installation.lua')
local sensor=dofile(base..'TGP/loadout.lua')
dofile(base..'devices.lua')
local rwrDevice=devices.RWR
return function(dev)
    local M={};local handles={};local sequence=0;local pressed={}
    local rwrFeed=dofile(base..'Systems/ElectricalPower.lua')('RWR')
    local function h(n)if not handles[n]then handles[n]=get_param_handle(n)end;return handles[n]end
    local function get(n)return h(n):get()end
    local function set(n,v)h(n):set(v)end
    local function arg(n)
        local v=get_cockpit_draw_argument_value(n)
        return type(v)=='number'and v==v and math.abs(v)<math.huge and v or 0
    end
    local function on(n)return arg(n)>.01 and 1 or 0 end
    local function dim(n)return math.max(0,math.min(1,arg(n)))end
    for i in ipairs(catalogue.names)do dev:listen_command(3400+i);dev:listen_command(3500+i)end
    for i in ipairs(panel.rows)do
        dev:listen_command(panel.commandBase+i);dev:listen_command(panel.closeCommandBase+i)
    end
    local function feedback(message,command,value,seconds)
        if type(print_message_to_user)=='function'then print_message_to_user(message,seconds)end
        -- User-action diagnostics only; no frame-rate logging or settings changes.
        if log and type(log.write)=='function'and log.INFO then
            pcall(log.write,'AH6L_BREAKER',log.INFO,string.format('command=%d value=%g %s',command,value,message))
        end
    end
    function M:reset()
        sequence=0;pressed={};set('ELEC_REQUEST_SCHEMA',0);set('ELEC_REQUEST_SEQ',0)
        for _,name in ipairs(catalogue.names)do set('ELEC_CB_'..name..'_OPEN',0);set('ELEC_REQUEST_'..name,0)end
    end
    function M:command(command,value)
        local originalCommand,originalValue=command,value
        local target,open=panel.lookup(command)
        if target then
            -- Both mouse buttons send positive press pulses. Zero is release,
            -- never CLOSE: keyboard/HOTAS state must survive mouse release too.
            if value~=1 then return true end
            local group=target.group and groupIndex[target.group]
            if not group then
                feedback(target.label..': not independently modeled; no electrical effect',originalCommand,originalValue,3)
                return true
            end
            command=3500+group -- Same state owner and semantics as keyboard/HOTAS.
            value=open
        end
        local i=command-3400;local toggle=i>=1 and i<=#catalogue.names and i%1==0
        if not toggle then i=command-3500 end
        if i<1 or i>#catalogue.names or i%1~=0 then return false end
        if value~=0 and value~=1 then return true end
        local key='ELEC_CB_'..catalogue.names[i]..'_OPEN'
        if toggle then
            if value==0 then pressed[i]=nil;return true end
            if pressed[i]then return true end
            pressed[i]=true;set(key,get(key)==1 and 0 or 1)
        else set(key,value)end
        feedback(catalogue.names[i]..' breaker '..(get(key)==1 and'OPEN'or'CLOSED'),originalCommand,originalValue,2)
        return true
    end
    function M:update()
        local reignition=arg(13)
        local r={PUMP=on(12),GOVERNOR=(math.abs(arg(158))+math.abs(arg(164))>0 and 2 or 1),
            ATTITUDE=on(20),HEADING=1,ARGUS=1,GPS=on(73),TACAN=arg(123)>.1 and 1 or 0,
            ARC186=on(90),ARC182=on(98),ARC210=0,INTERCOM=1,RADALT=1,RWR=on(144),
            VIDS=1,FQI=1,CLOCK=1,CAUTION=1,LANDING=math.max(on(159),on(165)),
            POSITION=arg(23)==0 and 0 or(arg(23)>0 and .2 or 1),RADIO_LIGHTS=dim(28),
            PANEL_LIGHTS=dim(29),AMS_LIGHTS=dim(33),WEAPONS=on(59),
            LEFT_GUN=get('ELEC_GUN_LEFT_REQUEST'),RIGHT_GUN=get('ELEC_GUN_RIGHT_REQUEST'),
            MFD_PILOT=0,MFD_COPILOT=0,KEYPAD=0,SENSOR=0,PITOT=on(11),STARTER=0,GENERATOR=0,INVERTER=0,
            -- Average normal-flash demand, independent of flash phase/delivered power.
            -- No modeled IR emitter/demand is invented for the CVRT position.
            STROBE=arg(24)<-.5 and (arg(25)>.5 and .5 or 1) or 0,
            AUTO_REIGN=reignition>=.9 and reignition<=1 and 1 or 0}
        -- ARC210 function index 1 is OFF; TEST/TR+G/TR/ADF use electronics.
        local mode=math.floor(arg(107)*6+.5)
        r.ARC210=(mode==0 or mode>=2)and 1 or 0
        if get('ELEC_LIGHT_KILL_REQUEST')==1 then r.LANDING=0;if arg(23)<0 then r.POSITION=0 end end
        if get('ELEC_LIGHT_KILL_REQUEST')==1 then r.STROBE=0 end
        -- Routed *logical cockpit* PTT, not a claim about native VOIP/SRS TX.
        local owner=get('AH6L_PTT_ROUTED_DEVICE')
        local radio=({[17]='ARC186',[18]='ARC182',[24]='ARC210'})[owner]
        local txMode=(radio=='ARC186'and arg(90)==.5) or(radio=='ARC182'and(arg(98)==.25 or arg(98)==.5))
            or(radio=='ARC210'and(mode==3 or mode==4))
        if radio and txMode and get('AH6L_PTT_HELD')==1 and r[radio]>0 then r[radio]=2 end
        local complete=true;local sensorRequested=false
        if installed.sample(GetDevice)then
            complete=get('AH6L_ELECTRICAL_ADAPTER_SCHEMA')==1
            r.KEYPAD=1
            for _,side in ipairs({'PILOT','COPILOT'})do
                local p='AH6LMFD_'..side..'_'
                -- Use only the versioned requested latch, never delivered POWER.
                local requested=get(p..'REQUESTED_POWER')==1
                local brightness=get('AH6LMFDL_'..side..'_SYM')
                if type(brightness)~='number'or brightness~=brightness then brightness=1 end
                r['MFD_'..side]=requested and(get(p..'UNFOLDED')==1 and(.7+.3*math.max(0,math.min(1,brightness)))or .15)or 0
                sensorRequested=sensorRequested or(requested and get(p..'PAGE')==0
                    and get('ELEC_CB_MFD_'..side..'_OPEN')==0)
            end
        end
        -- Physical loadout inventory, not the native sensor's power-gated output.
        if sensorRequested and installed.tgpAllowed()and sensor.sample(GetDevice)then
            r.SENSOR=1
            if get('AH6LCAMERA_LASER_STATE')==1 then r.SENSOR=2 end
        end
        sequence=sequence+1;set('ELEC_REQUEST_SEQ',-sequence)
        for _,name in ipairs(catalogue.names)do
            local v=r[name]or 0
            if type(v)~='number'or v~=v or v<0 or v>2 then v=0 end
            set('ELEC_REQUEST_'..name,v)
        end
        set('ELEC_REQUEST_SCHEMA',complete and 1 or 0);set('ELEC_REQUEST_SEQ',sequence)
        -- Wake the built-in receiver from this always-active owner, too: a
        -- powered-down native device need not continue invoking its Lua update.
        pcall(function()GetDevice(rwrDevice):set_power(r.RWR>0 and rwrFeed:get()>=20)end)
    end
    return M
end
