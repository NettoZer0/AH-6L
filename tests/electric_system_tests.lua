-- Actual Lua power adapters and indicator definitions; no simulator/native API.
local root=AH6L_TEST_ROOT or './'
local scripts=root..'Cockpit/Scripts/'
local values,clock,x={},0,0
local function param(name)
    return {get=function()return values[name] or 0 end,set=function(_,v)values[name]=v end}
end
local function device(path)
    local env=setmetatable({}, {__index=_G})
    env.LockOn_Options={script_path=scripts,common_script_path='mock-common/',init_conditions={birth_place='GROUND_COLD'}}
    env.package={loadlib=function()error('Native library access forbidden')end}
    env.require=function(name)
        if name=='i_18n' then return {translate=function(s)return s end}end
        if name=='lfs' then return {writedir=function()return 'UNUSED-MOCK/'end}end
        if name=='Weather' then return {getTemperatureAndPressureAtPoint=function()return 288.15,101325 end}end
        if name=='terrain' then return {
            convertMetersToLatLon=function(px,pz)return px/100000,pz/100000 end,
            convertLatLonToMeters=function(lat,lon)return lat*100000,lon*100000 end,
            isVisible=function()return true end}end
        error('Unexpected module '..name)
    end
    env.get_param_handle=param
    env.get_model_time=function()return clock end
    env.get_plugin_option_value=function()return false end
    env.get_base_data=function()return {
        getSelfCoordinates=function()return x,100,0 end,
        getSelfVelocity=function()return 50,0,0 end,
        getHeading=function()return 0 end,getMagneticHeading=function()return .1 end,
        getPitch=function()return .2 end,getRoll=function()return -.1 end,
        getRadarAltitude=function()return 100 end}end
    env.get_mission_route=function()return {{x=0,y=0,name='HOME'},{x=1000,y=0,name='NEXT'},{x=2000,y=0,name='LAST'}}end
    env.get_terrain_related_data=function()return nil end
    env.make_default_activity=function()end
    env.get_cockpit_draw_argument_value=function()return 0 end
    env.set_aircraft_draw_argument_value=function(arg,v)env.exterior[arg]=v end
    env.exterior={};env.arguments={}
    env.GetDevice=function()return {set_argument_value=function(_,arg,v)env.arguments[arg]=v end}end
    env.GetSelf=function()return {
        listen_command=function()end,
        performClickableAction=function(_,command,value)env.SetCommand(command,value)end}end
    env.dofile=function(file)
        if file=='mock-common/elements_defs.lua' then return end
        return setfenv(assert(loadfile(file)),env)()
    end
    env.dofile(scripts..path)
    return env
end
local function supply(dc,ac,radio)
    values.DC_Bus_Voltage=dc;values.AC_26_Bus_Voltage=ac
    values.AC_115_Bus_Voltage=ac>0 and 115 or 0;values.Radio_Bus_Voltage=radio or 0
end

-- Independent device states, one real numeric control link and receiver owner.
local tnl=device('TNL3100/device/TNL3100_Device.lua')
local argus=device('ARGUS7000/device/ARGUS7000_Device.lua')
tnl.post_initialize();argus.post_initialize()
local function tick()
    clock=clock+.1;tnl.update();argus.update();tnl.update()
end
supply(28,0,0);tnl.SetCommand(tnl.device_commands.TNL_PWR,1)
for i=1,50 do tick()end
assert(values.TNL3100_Power==1 and values.TNL3100_Ready==1,'Trimble needs DC, not INV or radio master')
assert(values.ARGUS_Power==0,'ARGUS still requires its AC supply')
assert(values.TNL3100_Line1:find('NAV'),'Hosted receiver remains active, not POWER OFF')
local function tnlTap(command)
    tnl.SetCommand(command,1);tnl.SetCommand(command,0);tick()
end
tnlTap(tnl.device_commands.TNL_WPT)
assert(values.TNL3100_Line1:find('WPT'),'Actual queued Trimble key works with inverter off')
tnlTap(tnl.device_commands.TNL_NAV)
-- Navigation continues through an approached waypoint while the map is dark.
x=700;tick();for position=720,800,20 do x=position;tick()end
assert(values.TNL3100_Line1:find('LAST'),'GPS sequencing survives inverter loss')
supply(28,26,0);tick();assert(values.ARGUS_Power==1)
assert(values.ARGUS_ActiveWaypoint==3,'Map restoration does not reset receiver route')
supply(28,0,28);tick()
assert(values.TNL3100_Power==1 and values.ARGUS_Power==0)
supply(0,26,28);tick()
assert(values.TNL3100_Power==0 and values.TNL3100_Ready==0 and values.ARGUS_Power==0,'AC/radio cannot bypass missing DC')
supply(28,26,0);tnl.SetCommand(tnl.device_commands.TNL_PWR,0);tick()
assert(values.TNL3100_Power==0 and values.ARGUS_Power==1,'Map power does not force local GPS switch on')
for _,bad in ipairs({0/0,math.huge,-math.huge,-1,16})do
    supply(bad,26,28);tnl.SetCommand(tnl.device_commands.TNL_PWR,1);tick()
    assert(values.TNL3100_Power==0 and values.ARGUS_Power==0,'Invalid/low DC fails closed')
end

-- TACAN was previously able to receive with all aircraft power off.
local tacan=device('Systems/TACAN.lua')
tacan.BEACON_TYPE_TACAN=4;tacan.BEACON_TYPE_VORTAC=5
tacan.beacons={{channel=1,type=4,position={10000,0,0},callsign='TEST'}}
tacan.getTACANFrequency=function()return 0 end
x=0;supply(0,26,28);tacan.update()
assert(values.TACAN_RANGE==-1 and values.TACAN_BEARING==-1 and values.TACAN_TTG_Hour==0)
supply(28,0,0);tacan.update()
assert(values.TACAN_RANGE>0 and values.TACAN_IDENT=='TEST','TACAN needs DC/local knob, not INV/radio master')
tacan.SetCommand(tacan.device_commands.TACANPwrVol,0);tacan.update()
assert(values.TACAN_RANGE==-1 and values.TACAN_TTG_Min==0)
tacan.SetCommand(tacan.device_commands.TACANPwrVol,.5)
-- Exercise the actual TACAN device, including its private lookup boundary,
-- with a synthetic mission and no native libraries loaded.
local ready,live,calls=false,true,0
tacan.safe_do_mission_file=function()
    local action={id='ActivateBeacon',params={channel=16,AA=true,modeChannel='Y',unitId=77,callsign='AIR'}}
    local point={task={params={tasks={{params={action=action}}}}}}
    local group={groupId=9,units={{unitId=77}},route={points={point}}}
    return true,{mission={coalition={blue={country={{plane={group={group}}}}}}}}
end
tacan.package.loadlib=function(path,entry)
    assert(path:match('/StockADF%.dll$') and entry=='luaopen_StockADF')
    return function()
        return {read_only=true,version_gate=true,beacon_ready=ready,
            beacon_position=function(group,id,slot)
                calls=calls+1;assert(group==9 and id==77 and slot==1)
                if live then return {x=3000,y=200,z=0} end
                return false,'unit'
            end}
    end
end
tacan.beacons={{type=4,channel=16,position={9000,0,0},callsign='LAND'}}
tacan.post_initialize();tacan.update()
assert(calls==0 and values.TACAN_IDENT=='LAND' and values.AH6L_TCN_AA==0 and values.AH6L_TCN_Y==0)
ready=true;tacan.post_initialize();tacan.update()
assert(calls>0 and values.TACAN_IDENT=='LAND' and values.TACAN_TTG_Min>0)
tacan.SetCommand(tacan.device_commands.TACAN_AA_AG,1)
assert(values.TACAN_IDENT==' ' and values.TACAN_RANGE==-1 and values.TACAN_TTG_Min==0)
tacan.update();assert(values.TACAN_RANGE==-1)
tacan.SetCommand(tacan.device_commands.TACAN_XY,1);tacan.update()
assert(values.TACAN_IDENT=='AIR' and values.AH6L_TCN_MOBILE==1)
live=false;tacan.update();assert(values.TACAN_RANGE==-1 and values.AH6L_TCN_MOBILE==0)
live=true;tacan.update();assert(values.TACAN_IDENT=='AIR')
-- ARGUS INFO drives the same selector; a dark ARGUS cannot reset it.
tick();assert(values.AH6L_TCN_Y==1)
supply(28,26,0);tick()
argus.GetDevice=function(id)assert(id==argus.devices.TACAN);return tacan.GetSelf()end
local function tap(command)
    argus.SetCommand(command,1);argus.SetCommand(command,0)
end
for i=1,3 do tap(argus.device_commands.ArgusAUXbutton) end
tap(argus.device_commands.ArgusINFObutton)
assert(values.AH6L_TCN_Y==0 and values.AH6L_TCN_MOBILE==0 and values.TACAN_BEARING==-1)
tacan.SetCommand(tacan.device_commands.TACAN_AA_AG,0);tacan.update()
assert(values.TACAN_IDENT=='LAND')
for _,bad in ipairs({0/0,math.huge,-math.huge,0,17.9})do
    supply(bad,26,28);tacan.update();assert(values.TACAN_RANGE==-1)
end

-- Preserve the DC attitude indicator; do not confuse it with AC heading gyros.
local avionics=device('Systems/Avionics.lua')
supply(28,0,0);avionics.SetCommand(avionics.device_commands.AttIndPwrSw,1);avionics.updateAttInd()
assert(values.AttInd_Pitch==.2 and values.AttInd_Roll==-.1,'Attitude indicator operates without INV/radio master')
avionics.SetCommand(avionics.device_commands.AttIndPwrSw,0);avionics.updateAttInd()
assert(values.AttInd_Pitch==0 and values.AttInd_Roll==0)

local lighting=device('Systems/Lighting.lua')
supply(28,0,0);lighting.SetCommand(lighting.device_commands.PositionLights,1);lighting.update()
assert(lighting.exterior[201]==1)
supply(0,26,28);lighting.update()
assert(lighting.exterior[201]==0 and lighting.exterior[190]==0 and lighting.exterior[208]==0,'Covert light cannot latch through power loss')

-- Evaluate power controllers from the actual indicator definition, not copied gates.
local function indicator(path)
    local env=device('command_defs.lua');local elements={}
    env.SetScale=function()end;env.MakeFont=function()return 'font'end;env.MakeMaterial=function()return 'material'end
    env.CreateElement=function()return {}end;env.create_guid_string=function()return 'test-guid'end
    env.set_circle=function()end
    env.h_clip_relations={REWRITE_LEVEL=1,compare=2}
    env.Add=function(element)elements[element.name]=element end
    env.dofile(scripts..path)
    return function()
        local base=elements.base
        for _,c in ipairs(base.controllers)do
            assert(c[1]=='parameter_in_range')
            local v=values[base.element_params[c[2]+1]] or 0
            if v~=v or v<c[3] or v>c[4]then return false end
        end
        return true
    end
end
local dhi=indicator('DigitalHeadingIndicator/base_page.lua')
local fuel=indicator('FuelIndicator/base_page.lua')
local vids=indicator('VIDS/LeftDisplay/base_page.lua')
for _,ac in ipairs({0,26})do
    supply(28,ac,0)
    assert(dhi()==(ac==26) and fuel() and vids(),'Only DHI among these indicators requires INV')
end
supply(0,26,28);assert(not dhi() and not fuel() and not vids())
-- Manual cuts affect actual device behaviour without changing the source bus.
supply(28,26,28);tnl.SetCommand(tnl.device_commands.TNL_PWR,1);tick()
values.ELEC_CB_GPS_OPEN=1;tick();assert(values.TNL3100_Power==0 and values.ARGUS_Power==1)
values.ELEC_CB_GPS_OPEN=0;tick();assert(values.TNL3100_Power==1)
values.ELEC_CB_ARGUS_OPEN=1;tick();assert(values.ARGUS_Power==0 and values.TNL3100_Power==1)
values.ELEC_CB_ARGUS_OPEN=0
values.ELEC_CB_TACAN_OPEN=1;tacan.update();assert(values.TACAN_RANGE==-1)
values.ELEC_CB_TACAN_OPEN=0
avionics.SetCommand(avionics.device_commands.AttIndPwrSw,1)
values.ELEC_CB_ATTITUDE_OPEN=1;avionics.updateAttInd();assert(values.AttInd_Pitch==0)
values.ELEC_CB_ATTITUDE_OPEN=0;avionics.updateAttInd();assert(values.AttInd_Pitch==.2)
for _,row in ipairs({{'HEADING',dhi},{'FQI',fuel},{'VIDS',vids}})do
    values['ELEC_CB_'..row[1]..'_OPEN']=1;assert(not row[2]())
    values['ELEC_CB_'..row[1]..'_OPEN']=0;assert(row[2]())
end
-- Real demand publisher / manual breaker controls, independent of delivered ON.
local requestEnv=device('command_defs.lua');local args={}
requestEnv.get_cockpit_draw_argument_value=function(n)return args[n]or 0 end
local permissions={AllowMFDInstallation=1,AllowTGPInstallation=1}
local equipment={[6]={CLSID='{AH6L_MX15D_CHIN}',count=1},[7]={CLSID='{AH6L_MFD_MFK_KIT}',count=1}}
requestEnv.get_aircraft_property_or_nil=function(key)return permissions[key]end
requestEnv.GetDevice=function()return {get_station_info=function(_,index)return equipment[index]end}end
local owner=requestEnv.dofile(scripts..'Systems/ElectricalRequests.lua')({listen_command=function()end})
owner:reset();args[90]=1;args[98]=.25;args[107]=4/6;args[159]=1;args[73]=1
values.AH6L_ELECTRICAL_ADAPTER_SCHEMA=1
values.AH6LMFD_PILOT_REQUESTED_POWER=1;values.AH6LMFD_PILOT_UNFOLDED=1;values.AH6LMFD_PILOT_PAGE=0
values.AH6LMFD_COPILOT_REQUESTED_POWER=1;values.AH6LMFD_COPILOT_UNFOLDED=1;values.AH6LMFD_COPILOT_PAGE=0
owner:update();assert(values.ELEC_REQUEST_SCHEMA==1 and values.ELEC_REQUEST_SENSOR==1)
for _,field in ipairs({'AllowTGPInstallation','AllowMFDInstallation'})do
    permissions[field]=0;owner:update()
    assert(values.ELEC_REQUEST_SENSOR==0)
    assert(values.ELEC_REQUEST_KEYPAD==(field=='AllowTGPInstallation'and 1 or 0))
    permissions[field]=1
end
equipment[7].count=0;owner:update()
for _,name in ipairs({'SENSOR','KEYPAD','MFD_PILOT','MFD_COPILOT'})do assert(values['ELEC_REQUEST_'..name]==0)end
equipment[7].count=1;equipment[6].count=0;owner:update()
assert(values.ELEC_REQUEST_SENSOR==0 and values.ELEC_REQUEST_KEYPAD==1 and values.ELEC_REQUEST_MFD_PILOT>0)
equipment[6].count=1;owner:update()
assert(values.ELEC_REQUEST_ARC182==1 and values.ELEC_REQUEST_ARC210==1 and values.ELEC_REQUEST_LANDING==1)
values.AH6L_PTT_HELD=1;values.AH6L_PTT_ROUTED_DEVICE=17
owner:update();assert(values.ELEC_REQUEST_ARC186==1,'DF must not request transmitter power')
args[90]=.5;owner:update();assert(values.ELEC_REQUEST_ARC186==2)
values.AH6L_PTT_HELD=1;values.AH6L_PTT_ROUTED_DEVICE=18;owner:update();assert(values.ELEC_REQUEST_ARC182==2)
args[98]=.75;owner:update();assert(values.ELEC_REQUEST_ARC182==1,'DF request is not TX')
args[98]=.25
supply(0,0,0);values.ARC182_ON=0;values.AH6LMFD_PILOT_POWER=0;owner:update()
assert(values.ELEC_REQUEST_ARC182==2 and values.ELEC_REQUEST_MFD_PILOT>0 and values.ELEC_REQUEST_SENSOR==1,'Brownout must not erase requested demand')
local catalogue=requestEnv.dofile(scripts..'Systems/ElectricalCatalogue.lua')
for i,name in ipairs(catalogue.names)do
    assert(owner:command(3400+i,1));assert(values['ELEC_CB_'..name..'_OPEN']==1)
    owner:command(3400+i,1);assert(values['ELEC_CB_'..name..'_OPEN']==1,'No repeat toggling while held')
    owner:command(3400+i,0);owner:command(3500+i,0);assert(values['ELEC_CB_'..name..'_OPEN']==0)
    owner:command(3500+i,1);owner:command(3500+i,0/0);assert(values['ELEC_CB_'..name..'_OPEN']==1)
    owner:command(3500+i,0)
end
assert(#catalogue.profile(function(s)return s end,3)==#catalogue.names*3)
values.AH6L_ELECTRICAL_ADAPTER_SCHEMA=0;owner:update();assert(values.ELEC_REQUEST_SCHEMA==0,'Missing component cannot imply valid zero head demand')
owner:reset();assert(values.ELEC_REQUEST_SEQ==0 and values.ELEC_CB_GENERATOR_OPEN==0)
print('PASS: actual Trimble/ARGUS adapters/link/receiver, inverter-independent GPS sequencing, DC TACAN/attitude, light power loss and indicator bus gates')
