dofile(LockOn_Options.script_path.."command_defs.lua")

local dev = GetSelf()
local update_time_step = 0.05 -- Resolve the 0.1 s flash without frame-rate dependence.
make_default_activity(update_time_step)

local cockpitDev = GetDevice(0)



DCbusVoltage  = get_param_handle("DC_Bus_Voltage")
local feed=dofile(LockOn_Options.script_path..'Systems/ElectricalPower.lua')
local landing,position=feed('LANDING'),feed('POSITION')
local strobes=feed('STROBE')
local radioLights,panelLights,amsLights=feed('RADIO_LIGHTS'),feed('PANEL_LIGHTS'),feed('AMS_LIGHTS')
local killRequest=get_param_handle('ELEC_LIGHT_KILL_REQUEST')
killRequest:set(0)

local P_LdgingLghtSw = 0
local CP_LdgingLghtSw = 0
local posLightSw = 0
local strobeModeSw,strobeTopOnlySw = 0,0
--local formationBrightness = 0
local radioBrght = 0
local panelBrght = 0
local AMSbackBrght = 0
local LightingKill = false
local killPressed = false

local function finite(v)
	return type(v)=='number' and v==v and math.abs(v)<math.huge
end
local function powered()
	local v=DCbusVoltage:get()
	return finite(v) and v>=15 and v<=40
end

function post_initialize()
	LightingKill=false;killPressed=false;killRequest:set(0)
	local birth = LockOn_Options.init_conditions.birth_place
    if birth=="GROUND_HOT" or birth=="AIR_HOT" then 	 
        dev:performClickableAction(device_commands.PositionLights, -1)
    elseif birth=="GROUND_COLD" then
		dev:performClickableAction(device_commands.PositionLights, 0)
    end
	dev:performClickableAction(device_commands.AntiCollision,0) -- BOTH, lower detent.
	dev:performClickableAction(device_commands.CovertLight,
		(birth=="GROUND_HOT" or birth=="AIR_HOT") and -1 or 0)
	dev:performClickableAction(device_commands.RadioLightKnob, 0.8)
	dev:performClickableAction(device_commands.AMSBacklightKnob, 0.8)
	dev:performClickableAction(device_commands.PanelLightKnob, 0.8)
end


dev:listen_command(Keys.LandingLight)
function SetCommand(command,value)
	if not finite(value) then return end
    if command == device_commands.P_LandingLightSw then
        P_LdgingLghtSw = value
	elseif command == device_commands.CP_LandingLightSw then
        CP_LdgingLghtSw = value
    elseif command == device_commands.PositionLights then
		posLightSw=value
    elseif command == device_commands.AntiCollision then
		if value==0 or value==1 then strobeTopOnlySw=value end
    elseif command == device_commands.CovertLight then
		if value==-1 or value==0 or value==1 then
			strobeModeSw=value
			if value==1 and type(print_message_to_user)=='function' then
				print_message_to_user('STROBE CVRT: visible strobes suppressed; IR emitter not modeled',3)
			end
		end
   -- elseif command == device_commands.Formation then
		--formationBrightness = value
	elseif command == Keys.LandingLight then
		dev:performClickableAction(device_commands.P_LandingLightSw, 1-P_LdgingLghtSw)
	elseif command == device_commands.RadioLightKnob then
		radioBrght = value
	elseif command == device_commands.PanelLightKnob then
		panelBrght = value
	elseif command == device_commands.AMSBacklightKnob then
		AMSbackBrght = value
	elseif command == device_commands.LightKillSw then
		if value==0 then killPressed=false
		elseif value==1 and not killPressed then
			killPressed=true;LightingKill = not LightingKill
			killRequest:set(LightingKill and 1 or 0)
		end
	end
end


local function updateExternalLights()
	if powered() then
	--	set_aircraft_draw_argument_value(51,extlight_taxi) -- 51 is animation to move landing lights open, 208 for actual light beam
		set_aircraft_draw_argument_value(208,math.max(P_LdgingLghtSw, CP_LdgingLghtSw))
		
		if posLightSw<=0 then
			set_aircraft_draw_argument_value(190,-posLightSw)
			set_aircraft_draw_argument_value(201, 0)
		else -- covert
			set_aircraft_draw_argument_value(190,0)
			set_aircraft_draw_argument_value(201, 1)
		end
	--	set_aircraft_draw_argument_value(88,formationBrightness)
	else		-- no electrical power, turn lights off
	--	set_aircraft_draw_argument_value(51,0) 
		set_aircraft_draw_argument_value(208,0) 
		set_aircraft_draw_argument_value(190,0)
		set_aircraft_draw_argument_value(201,0)
	--	set_aircraft_draw_argument_value(88,0)
	end
	
	if LightingKill then
		set_aircraft_draw_argument_value(190,0)
		set_aircraft_draw_argument_value(208,0)
	end
	if landing:get()<15 then set_aircraft_draw_argument_value(208,0)end
	if position:get()<15 then set_aircraft_draw_argument_value(190,0);set_aircraft_draw_argument_value(201,0)end
	-- One shared clock, independent outputs. CVRT has no invented visible/IR emitter.
	local now=type(get_model_time)=='function' and get_model_time() or nil
	local flash=finite(now) and now>=0 and now%0.8<0.1
	local lit=powered() and strobes:get()>=15 and not LightingKill and strobeModeSw==-1 and flash
	set_aircraft_draw_argument_value(191,lit and 1 or 0)
	set_aircraft_draw_argument_value(192,lit and strobeTopOnlySw==0 and 1 or 0)
end

local function updateInternalLights()

	if powered() then
		cockpitDev:set_argument_value(453, radioBrght)
		cockpitDev:set_argument_value(400, panelBrght)
		cockpitDev:set_argument_value(450, AMSbackBrght)
	else -- no electrical power, turn lights off
		cockpitDev:set_argument_value(453, 0)
		cockpitDev:set_argument_value(400, 0)
		cockpitDev:set_argument_value(450, 0)
	end
	if radioLights:get()<15 then cockpitDev:set_argument_value(453,0)end
	if panelLights:get()<15 then cockpitDev:set_argument_value(400,0)end
	if amsLights:get()<15 then cockpitDev:set_argument_value(450,0)end
end


function update() 
	updateExternalLights()
	updateInternalLights()
end


need_to_be_closed = false
