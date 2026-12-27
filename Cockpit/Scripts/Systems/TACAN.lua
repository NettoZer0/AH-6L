dofile(LockOn_Options.script_path.."devices.lua")
dofile(LockOn_Options.script_path.."command_defs.lua")
dofile(LockOn_Options.script_path.."utilityFunctions.lua")

update_time_step = 0.1
make_default_activity(update_time_step) 
local dev = GetSelf()
local mainPanelDev = GetDevice(0)
local sensor_data = get_base_data()
local Terrain = require('terrain')
local Beacon=dofile(LockOn_Options.script_path..'Radios/BeaconNavigation.lua')
local tracks,lookup={},nil
local bandY=get_param_handle('AH6L_TCN_Y')
local airToAir=get_param_handle('AH6L_TCN_AA')
local channelDisplay=get_param_handle('AH6L_TCN_CHANNEL')
local mobile=get_param_handle('AH6L_TCN_MOBILE')
local arc186=get_param_handle('ARC186_TUNED_HZ')
local arcOn=get_param_handle('ARC186_ON')
local loc={}
for _,key in ipairs({'SELECTED','VALID','HZ','BEARING','IDENT','ANGLE','CROSS'}) do
    loc[key]=get_param_handle('AH6L_LOC_'..key)
end
-- The two receivers share terrain data only. The localizer uses ARC-186
-- power and tuning, independently of the TACAN knob and breaker.
local function localizer()
    local hz=arc186:get()
    local selected=arcOn:get()==1 and Beacon.locChannel(hz)
    local hit=selected and Beacon.localizer(beacons,hz,{sensor_data.getSelfCoordinates()},Terrain.isVisible)
    loc.SELECTED:set(selected and 1 or 0);loc.HZ:set(hz or 0)
    loc.VALID:set(hit and 1 or 0);loc.IDENT:set(hit and hit.ident or ' ')
    loc.ANGLE:set(hit and hit.angle or 0);loc.CROSS:set(hit and hit.cross or 0)
    loc.BEARING:set(hit and math.deg(hit.grid+sensor_data.getMagneticHeading()+sensor_data.getHeading())%360 or -1)
end
local function note(text)
    if log and log.write then log.write('AH6L_TCN',log.INFO or 3,text) end
end
local function loadMission()
    if not safe_do_mission_file then dofile(LockOn_Options.common_script_path..'tools.lua') end
    local ok,env=safe_do_mission_file('mission')
    if not ok or not env or not env.mission then return end
    tracks=Beacon.mission(env.mission)
    if #tracks>0 then
        local open=package.loadlib(LockOn_Options.script_path..'../../bin/StockADF.dll','luaopen_StockADF')
        local api=open and open()
        if api and api.read_only and api.version_gate and api.beacon_ready
            and type(api.beacon_position)=='function' then
            local reported={}
            lookup=function(group,id,slot)
                local pos,reason=api.beacon_position(group,id,slot)
                local status=pos and 'available' or reason or 'unavailable'
                if not reported[status] then
                    note('Mission position: '..status);reported[status]=true
                end
                return pos
            end
        end
        note('mission groups='..#tracks..' position service='..type(lookup))
    end
end
local DCbusVoltage=dofile(LockOn_Options.script_path..'Systems/ElectricalPower.lua')('TACAN')

-- AN/ARN-154(V) TACAN via F-3849 control panel

local tacanRange = get_param_handle("TACAN_RANGE")
local tacanBearing = get_param_handle("TACAN_BEARING")
local TACAN_IDENT = get_param_handle("TACAN_IDENT")
local TACAN_TTG_Hour = get_param_handle("TACAN_TTG_Hour")
local TACAN_TTG_Min = get_param_handle("TACAN_TTG_Min")
local TACAN_TTG_Sec = get_param_handle("TACAN_TTG_Sec")

local channelOnes = 1
local channelTens = 0
local TACANchannel = 1
local TACANvolume = 0.5


local nm2meter = 1852
local mps_to_knot = 1.94384
local lastMobile=false
local function clearSolution()
    lastMobile=false
    mobile:set(0)
    TACAN_IDENT:set(' ')
    tacanRange:set(-1)
    tacanBearing:set(-1)
    TACAN_TTG_Hour:set(0)
    TACAN_TTG_Min:set(0)
    TACAN_TTG_Sec:set(0)
end
clearSolution()

function post_initialize()
    dev:performClickableAction(device_commands.TACAN_AA_AG, 0)
    dev:performClickableAction(device_commands.TACAN_XY, 0)
	dev:performClickableAction(device_commands.TACAN1s, 0.6)
	dev:performClickableAction(device_commands.TACAN10s, 0.05)
	dev:performClickableAction(device_commands.TACANPwrVol, 0.5)
	
	--ref file: DCS World OpenBeta\Mods\terrains\Caucasus\Beacons.lua
	fileName =  get_terrain_related_data("beacons") or get_terrain_related_data("beaconsFile")
	if fileName then 
		local f = loadfile(fileName)
		if f then
			f()
		end
	end
    local success=pcall(loadMission)
    if not success then note('Mission beacon data unavailable') end
end


function SetCommand(command,value)
    local previous=TACANchannel
    if command == device_commands.TACAN1s then
		channelOnes = math.floor(value*10+0.1)
		TACANchannel = channelTens + channelOnes	
	elseif command == device_commands.TACAN10s then
		channelTens = math.floor(value*20+0.1)*10
		TACANchannel = channelTens + channelOnes
	elseif command == device_commands.TACANPwrVol then
		TACANvolume = value
    elseif command==device_commands.TACAN_AA_AG or command==device_commands.TACAN_XY then
        local selector=command==device_commands.TACAN_XY and bandY or airToAir
        local setting=value>=0.5 and 1 or 0
        if selector:get()~=setting then clearSolution() end
        selector:set(setting)
	end
    if previous~=TACANchannel then clearSolution() end
end


local function getTACAN_BearingRange()
    local band=bandY:get()==1 and 'Y' or 'X'
    local tuning={channel=TACANchannel,band=band,air=airToAir:get()==1}
    if TACANchannel>=1 and TACANchannel<=126 then
        if getTACANFrequency then tuning.hz=getTACANFrequency(TACANchannel,band) end
        if getPaired_VOR_FrequencyBy_TACAN_Channel then
            tuning.paired=getPaired_VOR_FrequencyBy_TACAN_Channel(TACANchannel,band)
        end
    end
    local hit=Beacon.tacan(beacons,tracks,tuning,get_model_time(),lookup,
        {sensor_data.getSelfCoordinates()},Terrain.isVisible)
    local moving=hit and hit.mobile or false
    if moving~=lastMobile then
        note(moving and 'Tracking mission TACAN '..TACANchannel..band or 'Mission signal lost')
        lastMobile=moving
    end
    mobile:set(moving and 1 or 0)
    if not hit then return -1,-1,' ' end
    local grid=math.deg(hit.grid)
    return (grid+math.deg(sensor_data.getMagneticHeading()+sensor_data.getHeading()))%360,
        hit.distance/nm2meter,hit.ident,grid
end

local function calculateTTG(range, bearing)
	if range<0 then range=0 end
	local Vx, Vy, Vz = sensor_data.getSelfVelocity()--- DCS world axis: x is +north, y is +up, z is +east
	
	local groundDir = math.deg(math.atan2(Vz,Vx))
	if groundDir < 0 then
		groundDir = groundDir +360
	end
	
	local groundSpeed = math.sqrt((Vx^2)+(Vz^2))*mps_to_knot
	if groundSpeed<5 then 
		--groundSpeed = 5
		groundDir = bearing
		return 0,0,0
	end
			
	local directVelocity = groundSpeed*math.cos(math.rad(groundDir-bearing))	--speed toward nav mark 
	if directVelocity<0.1 then 
		directVelocity=0.1 
		return 0,0,0	
	end
	
	local hoursToGo = (range/directVelocity)		
    local HrInt,frac = math.modf(hoursToGo)
    local minutesTG = math.floor(frac*60)
	local int1,frac1 = math.modf(frac*60)
	local secondsTG = frac1*60
	
	HrInt = limit(HrInt, 0, 99)
	if hoursToGo>99 then
		HrInt = 99
		minutesTG = 0
		secondsTG = 0
	end

	return HrInt, minutesTG, secondsTG
end

function update()
    localizer()

	-- animate number dials
	mainPanelDev:set_argument_value(324,channelOnes/10)
	if channelTens >= 100 then
		mainPanelDev:set_argument_value(326,0.1)
		mainPanelDev:set_argument_value(325,(channelTens-100)/100)
	else
		mainPanelDev:set_argument_value(326,0)
		mainPanelDev:set_argument_value(325,channelTens/100)
	end

    channelDisplay:set(TACANchannel)
    local gridBearing
	local volts = DCbusVoltage:get()
	local powered = type(volts)=="number" and volts==volts and volts<math.huge and volts>=18
	if powered and TACANvolume>0.1 then -- DC supply plus local power/volume control
		local TCNbearing, TCNrange, ID, grid = getTACAN_BearingRange()
        gridBearing=grid
		TACAN_IDENT:set(ID)
		tacanRange:set(TCNrange)
		tacanBearing:set(TCNbearing)
	else
        if #tracks>0 then Beacon.advance(tracks,get_model_time(),lookup) end
        clearSolution()
        return
	end

	local TCNHour, TCNMin, TCNSec = 0,0,0
	if tacanRange:get()>=0 then
		TCNHour, TCNMin, TCNSec = calculateTTG(tacanRange:get(), gridBearing)
	end
	TACAN_TTG_Hour:set(TCNHour)
	TACAN_TTG_Min:set(TCNMin)
	TACAN_TTG_Sec:set(TCNSec)

end

need_to_be_closed = false
