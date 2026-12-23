-- Actual lighting/clickable/profile/request code; no DCS, files or native DLLs loaded.
local root=AH6L_TEST_ROOT or'./'
local scripts=root..'Cockpit/Scripts/'
local e=setmetatable({}, {__index=_G});e._G=e
local values,args,external,internal,listeners,messages={},{},{},{},{},{}
local clock=0.05
e._=function(s)return s end
e.class_type={BTN=1,TUMB=2,LEV=3}
e.require=function(n)assert(n=='i_18n');return{translate=e._}end
e.LockOn_Options={script_path=scripts,init_conditions={birth_place='GROUND_COLD'}}
e.dofile=function(path)return setfenv(assert(loadfile(path)),e)()end
e.get_param_handle=function(n)return{get=function()return values[n]or 0 end,set=function(_,v)values[n]=v end}end
e.get_cockpit_draw_argument_value=function(n)return args[n]or 0 end
e.set_aircraft_draw_argument_value=function(n,v)external[n]=v end
e.get_model_time=function()return clock end
e.make_default_activity=function(dt)assert(dt==0.05)end
e.print_message_to_user=function(s)messages[#messages+1]=s end
local mapping={}
local dev={listen_command=function(_,c)listeners[c]=true end,set_power=function()end}
function dev:performClickableAction(c,v)
    if mapping[c]then args[mapping[c]]=v end
    e.SetCommand(c,v)
end
e.GetSelf=function()return dev end
e.GetDevice=function(id)
    if id==0 then return{set_argument_value=function(_,n,v)internal[n]=v end}end
    return dev
end
e.dofile(scripts..'devices.lua');e.dofile(scripts..'Systems/Lighting.lua')
local c=e.device_commands
mapping={[c.PositionLights]=23,[c.CovertLight]=24,[c.AntiCollision]=25,
    [c.P_LandingLightSw]=159,[c.CP_LandingLightSw]=165}
assert(c.CovertLight==3049 and c.AntiCollision==3050 and e.Keys.LandingLight==10007,'Retained native/legacy IDs')
local function set(command,value)dev:performClickableAction(command,value)end
local function tick(time)if time~=nil then clock=time end;e.update()end
values.DC_Bus_Voltage=28;values.ELEC_MODEL_SCHEMA=1
for _,n in ipairs({'LANDING','POSITION','STROBE','RADIO_LIGHTS','PANEL_LIGHTS','AMS_LIGHTS'})do values['ELEC_'..n..'_VOLTAGE']=28 end
e.post_initialize();tick();assert(external[191]==0 and external[192]==0 and args[24]==0 and args[25]==0)
set(c.PositionLights,-1);set(c.CovertLight,-1);tick()
assert(external[190]==1 and external[191]==1 and external[192]==1,'NORM/BOTH uses both existing emitters')
tick(.25);assert(external[191]==0 and external[192]==0,'Flash off interval')
tick(.85);assert(external[191]==1 and external[192]==1,'Model-time repeat, independent of update count')
set(c.AntiCollision,1);tick();assert(external[191]==1 and external[192]==0,'TOP inhibits lower beacon')
set(c.CovertLight,0);tick();assert(external[191]==0 and external[192]==0)
set(c.CovertLight,1);tick();assert(external[191]==0 and external[192]==0 and #messages==1,'No visible red flash in CVRT')
set(c.CovertLight,-1);set(c.AntiCollision,0)
values.ELEC_CB_STROBE_OPEN=1;tick();assert(external[191]==0 and external[192]==0 and external[190]==1)
values.ELEC_CB_STROBE_OPEN=0;values.ELEC_CB_POSITION_OPEN=1;tick()
assert(external[190]==0 and external[191]==1 and external[192]==1,'Independent position/strobe branches')
values.ELEC_CB_POSITION_OPEN=0
set(c.P_LandingLightSw,0);set(c.CP_LandingLightSw,1);tick();assert(external[208]==1,'Existing collective OR logic retained')
set(c.CP_LandingLightSw,0);set(c.P_LandingLightSw,1);tick();assert(external[208]==1)
values.ELEC_CB_LANDING_OPEN=1;tick();assert(external[208]==0 and external[191]==1)
values.ELEC_CB_LANDING_OPEN=0;tick();assert(external[208]==1)
set(c.LightKillSw,1);tick();assert(external[190]==0 and external[208]==0 and external[191]==0 and external[192]==0)
set(c.LightKillSw,1);assert(values.ELEC_LIGHT_KILL_REQUEST==1,'Duplicate press must not undo kill')
set(c.LightKillSw,0);set(c.LightKillSw,1);set(c.LightKillSw,0);tick();assert(external[191]==1 and external[208]==1)
for _,bad in ipairs({0/0,math.huge,-math.huge,-1,0,14.9,41})do
    values.DC_Bus_Voltage=bad;tick()
    for _,n in ipairs({190,191,192,201,208})do assert(external[n]==0,'Missing/invalid power cannot leave a light on')end
end
values.DC_Bus_Voltage=28;tick();assert(external[191]==1)
for _,bad in ipairs({0/0,math.huge,-math.huge,-1})do
    tick(bad);assert(external[191]==0 and external[192]==0,'Invalid clock fails closed')
end
for _,bad in ipairs({0/0,math.huge,-math.huge,.5,2,-2})do
    e.SetCommand(c.AntiCollision,bad);e.SetCommand(c.CovertLight,bad)
end
tick(.85);assert(external[191]==1 and external[192]==1,'Invalid switch values did not alter state')
e.LockOn_Options.init_conditions.birth_place='GROUND_HOT';e.post_initialize();tick()
assert(args[24]==-1 and args[25]==0 and external[191]==1 and external[192]==1)
e.LockOn_Options.init_conditions.birth_place='GROUND_COLD';e.post_initialize();tick()
assert(args[24]==0 and args[25]==0 and external[191]==0 and external[192]==0,'Mission reset clears modes')

-- Actual cockpit targets, not the stale commented 27/10 associations.
e.dofile(scripts..'clickabledata.lua')
local mode,selection=e.elements.PNT_24,e.elements.PNT_25
local testButton=e.elements.PNT_69
assert(testButton.device==e.devices.LIGHTING and testButton.action[1]==c.CautionTest)
assert(testButton.arg[1]==69 and testButton.use_release_message[1] and testButton.sound==nil)
assert(mode.device==e.devices.LIGHTING and mode.action[1]==c.CovertLight and mode.arg[1]==24)
assert(mode.arg_lim[1][1]==-1 and mode.arg_lim[1][2]==1)
assert(selection.device==e.devices.LIGHTING and selection.action[1]==c.AntiCollision and selection.arg[1]==25)
assert(selection.arg_lim[1][1]==0 and selection.arg_lim[1][2]==1)
assert(e.elements.PNT_27.device==e.devices.VIDS and e.elements.PNT_10.device==e.devices.EFM_HELPER)

-- Both real keyboard/HOTAS profiles expose exactly the same new unassigned IDs.
local catalogue=e.dofile(scripts..'CockpitBindings.lua')
local actions=catalogue.actions();local additions={}
for _,a in ipairs(actions)do if a.control.slot==109 or a.control.slot==110 then additions[a.id]=a end end
local helper={listen_command=function()end}
e.dispatch_action=function()error('Lighting must not dispatch an EFM-only command')end
local route=e.dofile(scripts..'Systems/CockpitInput.lua')(catalogue,e.devices,c,helper)
for _,kind in ipairs({'keyboard','joystick'})do
    e.folder=root..'Input/'..kind..'/'
    e.external_profile=function()return{keyCommands={},axisCommands={}}end
    e.defaultDeviceAssignmentFor=function()return{}end
    e.join=function(out,rows)for _,row in ipairs(rows)do out[#out+1]=row end end
    local profile=e.dofile(e.folder..'default.lua');local seen={};local count=0
    for _,row in ipairs(profile.keyCommands)do if additions[row.down]then
        assert(not seen[row.down]and not row.combos);seen[row.down]=true;count=count+1
    end end
    assert(count==9,'Four selection + five mode actions, unassigned on both profiles')
end
assert(route(12763,1));tick(.85);assert(args[24]==-1 and external[191]==1,'Actual NORM binding')
assert(route(12746,1));tick();assert(args[25]==1 and external[192]==0,'Actual TOP binding')
assert(route(12745,1));tick();assert(args[25]==0 and external[192]==1,'Actual BOTH binding')
assert(route(12764,1));tick();assert(args[24]==0 and external[191]==0,'Actual OFF binding')
assert(route(12765,1));tick();assert(args[24]==1 and external[191]==0,'Actual CVRT binding')

-- Actual demand owner: average load follows mechanical requests, never flash phase.
e.get_aircraft_property_or_nil=function()return false end
local owner=e.dofile(scripts..'Systems/ElectricalRequests.lua')({listen_command=function()end})
owner:reset();args[24]=-1;args[25]=0;owner:update();assert(values.ELEC_REQUEST_STROBE==1)
args[25]=1;owner:update();assert(values.ELEC_REQUEST_STROBE==.5)
values.DC_Bus_Voltage=0;external[191]=0;owner:update();assert(values.ELEC_REQUEST_STROBE==.5,'Brownout does not erase demand')
args[24]=0;owner:update();assert(values.ELEC_REQUEST_STROBE==0)
args[24]=1;owner:update();assert(values.ELEC_REQUEST_STROBE==0,'No invented IR consumption')
args[24]=-1;values.ELEC_LIGHT_KILL_REQUEST=1;owner:update();assert(values.ELEC_REQUEST_STROBE==0)
values.ELEC_LIGHT_KILL_REQUEST=0
local panel=e.dofile(scripts..'Systems/BreakerPanel.lua')
for i,row in ipairs(panel.rows)do if row.label=='STROBE LTS'then
    assert(row.group=='STROBE');assert(owner:command(panel.commandBase+i,1));assert(values.ELEC_CB_STROBE_OPEN==1)
end end
print('PASS: real strobe controls/profiles, retained IDs, TOP/BOTH, modes/clock, collective lights, power/breakers/kill and requested average load (not native visual acceptance)')
