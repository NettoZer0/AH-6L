-- Executes the actual physical producer, NAV controller and clipboard bridge.
-- Only DCS/native/environment calls are mocked. No simulator/profile/file writes.
local root=AH6L_TEST_ROOT or'./'
local scripts=root..'Cockpit/Scripts/'
local params,owners,rootCalls={},{},{}
local function eq(a,b)assert(a==b,tostring(a)..' ~= '..tostring(b))end
local function contains(s,part)assert(type(s)=='string'and s:find(part,1,true),tostring(s)..' lacks '..part)end
local clock=0
local north,east,yaw=0,0,0
local function context(path,owner,clipboardOn)
    local e=setmetatable({},{__index=_G});e._G=e
    e.LockOn_Options={script_path=path}
    e.dofile=function(name)return assert(setfenv(assert(loadfile(name)),e))()end
    e.get_param_handle=function(name)
        return{get=function()local v=params[name];if v==nil then return 0 end;return v end,
            set=function(_,v)
                -- Match the native binding's numeric-looking-string coercion.
                params[name]=type(v)=='string'and tonumber(v)or v;owners[name]=owner
            end}
    end
    e.GetSelf=function()return{listen_command=function()end}end
    e.make_default_activity=function()end
    e.get_aircraft_type=function()return'AH-6L'end
    e.get_aircraft_property_or_nil=function()return true end
    e.get_plugin_option_value=function()return clipboardOn end
    e.get_model_time=function()return clock end
    e.get_base_data=function()return{
        getSelfCoordinates=function()return north,100,east end,getSelfVelocity=function()return 0,0,0 end,
        getHeading=function()return yaw end,getMagneticHeading=function()return 0 end}end
    e.get_mission_route=function()return{{x=10000,y=10000,name='MISSION',alt=100,alt_type='BARO'}}end
    e.get_terrain_related_data=function(kind)
        if kind=='Airdromes'then return{
            [1]={display_name='ALPHA FIELD',code='AAAA',reference_point={x=1300,y=14400}},
            [2]={display_name='BRAVO PAD',code='BBBB',isHeliport=true,reference_point={x=1350,y=14450}}}end
    end
    e.require=function(name)
        eq(name,'terrain')
        return{convertLatLonToMeters=function(lat,lon)return lat*100,lon*100 end,
            convertMetersToLatLon=function(x,z)return x/100,z/100 end}
    end
    e.GetDevice=function(id)
        eq(id,20)
        return{performClickableAction=function(_,cmd,value)
            rootCalls[#rootCalls+1]={cmd,value}
            if value~=1 then return end
            local spec=e.dofile(scripts..'MFDL/layout.lua')
            for page,commands in pairs(spec.page_commands)do
                for side,c in ipairs(commands)do if cmd==c then params['AH6LMFD_'..(side==1 and'PILOT'or'COPILOT')..'_PAGE']=({FLT=2,TGP=0,HSD=1})[page]end end
            end
        end}
    end
    return e
end
-- Exercise the real display adapter before the bus is live. Mission start
-- selects the initial switch positions; supply availability remains separate.
local function start(birth,installed,expected)
    local device=context(scripts,'MFD')
    device.LockOn_Options.init_conditions=birth and {birth_place=birth}
    device.lfs={writedir=function()return ''end}
    device.GetDevice=function(id)
        eq(id,2)
        return {get_station_info=function()return nil end}
    end
    device.get_aircraft_property_or_nil=function(key)
        if key=='AllowMFDInstallation'then return nil end
        eq(key,'MFDsInstalled');return installed
    end
    device.dofile(scripts..'TGP/device.lua')
    eq(device.AH6LMFD_HOT_START,expected)
    eq(device.AH6LMFD_INSTALLED(),installed)
    eq(device.AH6LMFD_DC_AVAILABLE(),false)
    params.DC_Bus_Voltage=28
    eq(device.AH6LMFD_DC_AVAILABLE(),installed)
    eq(device.AH6LMFD_HOT_START,expected)
    params.DC_Bus_Voltage=0
end
start('GROUND_COLD',true,false)
start('GROUND_HOT',true,true)
start('AIR_HOT',true,true)
start('GROUND_HOT',false,true)
start('GROUND_COLD',false,false)
start(nil,true,nil)
start('UNKNOWN',true,nil)
params.AH6L_AVIONICS_KIT=1
params.DC_Bus_Voltage=28
for _,side in ipairs({'PILOT','COPILOT'})do
    params['AH6LMFD_'..side..'_POWER']=1;params['AH6LMFD_'..side..'_UNFOLDED']=1
    params['AH6LMFD_'..side..'_PAGE']=1
end
local producer=context(root..'Cockpit/MFK/','KEYPAD',true)
producer.dofile(root..'Cockpit/MFK/device.lua')
local nav=context(scripts,'NAV',true)
nav.dofile(scripts..'Modern/nav_device.lua')
local bridge=context(scripts,'CLIPBOARD',true)
bridge.dofile(scripts..'MFDL/clipboard_device.lua')
local function tick()
    clock=clock+.05;producer.update();nav.update()
end
tick();tick()
eq(owners.AH6LMFK_AVAILABLE,'KEYPAD');eq(owners.AH6LMFK_SCRATCH_AVAILABLE,'NAV')
eq(params.AH6LMFK_SCRATCH_ACTIVE,0)
for _,side in ipairs({'PILOT','COPILOT'})do
    eq(params['AH6LMFK_'..side..'_STATUS'],'');eq(params['AH6LMFK_'..side..'_STATUS_VISIBLE'],0)
end
local keys={};for _,row in ipairs(dofile(scripts..'Modern/mfk_keys.lua'))do keys[row.id]=row end
local function key(id)
    local k=assert(keys[id]);producer.SetCommand(k.press,1);producer.SetCommand(k.release,0)
end
local function typeText(text)for char in text:gmatch('.')do key(char==' 'and'SPC'or char=='.'and'DOT'or char=='-'and'MINUS'or char)end end
local layout=dofile(scripts..'MFDL/layout.lua')
local function click(side,keyName,direction)
    for i,row in ipairs(layout.controls)do
        if row.key==keyName then
            local cmd=layout.semantic_base+(side-1)*#layout.controls+i
            nav.SetCommand(cmd,direction or 1);nav.SetCommand(cmd,0);return
        end
    end
    error('No key '..keyName)
end
local function frame(side,field)return params['AH6LNAV_'..(side==1 and'PILOT'or'COPILOT')..'_'..field]end
local function newPoint(side)click(side,'B3');click(side,'R1');click(side,'L1');eq(frame(side,'PAGE_ID'),3)end

-- Exercise the actual child draw bridges, NAV listener and display setup menu.
for side,name in ipairs({'PILOT','COPILOT'})do
    local p='AH6LMFDL_'..name..'_';local m='AH6LMFD_'..name..'_'
    local other=side==1 and 'AH6LMFDL_COPILOT_'or 'AH6LMFDL_PILOT_'
    local child=context(root..'Cockpit/'..(side==1 and'MFD10/'or'MFD10Copilot/'),'BEZEL')
    child.dofile(child.LockOn_Options.script_path..'bridge.lua')
    child.class_type={BTN=1,LEV=3};child.dofile(child.LockOn_Options.script_path..'clickabledata.lua')
    -- A rearmed head starts folded. Its hinge stays accessible while
    -- the moving pick volumes must be refreshed at the open position.
    local hidden,updates={},{}
    child.get_clickable_element_reference=function(id)
        return {hide=function(_,value)hidden[id]=value end,
                update=function()updates[id]=(updates[id]or 0)+1 end}
    end
    local function pose(fitted,open)
        params.AH6L_AVIONICS_KIT=fitted
        params[m..'UNFOLDED']=open
        child.AH6LMFDL_DRAW()
        for id in pairs(child.elements)do
            local fixed=id=='AH6LL_PNT_FOLD_NUT'or id=='AH6LL_PNT_FOLD_HINGE'
            eq(hidden[id],fitted==0 or (not fixed and open==0))
        end
    end
    pose(0,0);pose(1,0);pose(1,1);pose(1,1)
    eq(updates.AH6LL_PNT_MODE,2)
    pose(1,0);pose(1,1)
    eq(updates.AH6LL_PNT_MODE,4)
    eq(updates.AH6LL_PNT_FOLD_HINGE,2)
    pose(0,1);pose(1,1)
    local knob=child.elements.AH6LL_PNT_SYM
    contains(knob.hint,'symbol brightness');contains(knob.hint,'Scroll')
    eq(knob.class[1],child.class_type.LEV);eq(#knob.class,1)
    eq(knob.device,1);eq(knob.action[1],layout.raw_bases[side]+18);eq(knob.arg[1],967)
    eq(knob.relative[1],false);eq(knob.cycle,false);eq(knob.gain[1],.1)
    eq(knob.arg_lim[1][1],.15);eq(knob.arg_lim[1][2],1)
    eq(knob.stop_action,nil);eq(knob.use_release_message,nil)
    -- Simulate the child bridge forwarding the axis value without a button release.
    local function turn(value)
        nav.SetCommand(layout.semantic_base+(side-1)*#layout.controls+18,value)
    end
    local brt=child.elements.AH6LL_PNT_BRT
    contains(brt.hint,'TGP camera');contains(brt.hint,'Scroll or drag')
    eq(brt.class[1],child.class_type.LEV);eq(#brt.class,1)
    eq(brt.action[1],layout.raw_bases[side]+19);eq(brt.arg[1],968)
    eq(brt.relative[1],false);eq(brt.cycle,false);eq(brt.gain[1],knob.gain[1])
    eq(brt.arg_lim[1][1],.1);eq(brt.arg_lim[1][2],1)
    eq(brt.stop_action,nil);eq(brt.use_release_message,nil)
    local function turnBrt(value)
        nav.SetCommand(layout.semantic_base+(side-1)*#layout.controls+19,value)
    end
    local function position()
        local _,_,v=child.AH6LMFDL_DRAW()
        return v
    end
    local detents=dofile(scripts..'MFDL/rig.lua')[name].mode_detent_arguments
    local function check(mode,knob)
        local selector,position=child.AH6LMFDL_DRAW()
        eq(selector,detents[mode]);assert(math.abs(position-knob)<1e-9)
        local brightness=params[p..'SYM']
        local ink=params[m..'PAGE']==0 and 1 or params[p..'INK']
        assert(math.abs(brightness-(1-params[p..'DIM'])*ink)<1e-9)
        eq(params[other..'DIM'],0)
        return brightness
    end
    eq(check('DAY',1),1)
    click(side,'MODE',-1)
    tick();assert(check('NT',1)>.2 and check('NT',1)<1)
    for i=1,10 do tick()end
    local night=check('NT',1);assert(night>0 and night<=.2)
    click(side,'MODE');for i=1,11 do tick()end;eq(check('DAY',1),1)
    click(side,'B1');click(side,'B4');click(side,'R1');click(side,'R2')
    for i=1,11 do tick()end
    eq(check('NT',1),night);contains(params[p..'DISPLAY_INFO'],'NIGHT')
    click(side,'L2');assert(check('NT',.95)<night)
    click(side,'L1');eq(check('NT',1),night)
    local previous=night
    for step=1,17 do
        turn(math.max(.15,1-step*.05))
        local value=check('NT',1-step*.05)
        assert(value>0 and value<previous);previous=value
    end
    for _,invalid in ipairs({0,-1,.14,1.01,0/0,math.huge})do
        turn(invalid);eq(check('NT',.15),previous)
    end
    click(side,'R1');for i=1,11 do tick()end;assert(check('DAY',.15)>previous)
    turn(.627);local partial=check('DAY',.627)
    turn(.83);assert(check('DAY',.83)>partial)
    turn(.627);eq(check('DAY',.627),partial)
    nav.SetCommand(knob.action[1],1);nav.SetCommand(knob.action[1],1)
    nav.SetCommand(knob.action[1],0);assert(check('DAY',.677)>partial)
    click(side,'L6');eq(params[p..'BRT'],.95)
    eq(position(),.95)
    turnBrt(.1);eq(position(),.15)
    turnBrt(.72);turnBrt(.462);eq(position(),.462)
    for _,invalid in ipairs({0,-1,.09,1.01,0/0,math.huge})do
        turnBrt(invalid);eq(position(),.462)
    end
    eq(params[other..'BRT'],1);eq(params[p..'SYM_KNOB'],.677)
    nav.SetCommand(brt.action[1],1);nav.SetCommand(brt.action[1],0)
    eq(position(),.512)
    click(side,'R5');eq(params[p..'CONT'],.95);assert(params[p..'HAZE']>0)
    click(side,'R6');eq(params[p..'COLR'],1);eq(params[other..'COLR'],0)
    click(side,'R3');eq(check('DAY',1),1);eq(params[p..'COLR'],0)
    click(side,'B3');click(side,'R1');click(side,'R4');eq(frame(side,'MAP_ON'),1)
    click(side,'R5');eq(frame(3-side,'MAP_ON'),0)
    north,east,yaw=-318321,635220,.65;tick()
    eq(frame(side,'MAP_N'),north);eq(frame(side,'MAP_E'),east);eq(frame(side,'MAP_ANGLE'),0)
    click(side,'R3');tick();eq(frame(side,'MAP_ANGLE'),-yaw)
    north,east,yaw=0,0,0;tick()
    eq(frame(side,'MAP_N'),0);eq(frame(side,'MAP_E'),0)
    click(side,'R3');click(side,'R1')
    click(side,'R4');eq(frame(side,'MAP_ON'),0)
    local decrease=3914+(side-1)*5
    nav.SetCommand(decrease,1);nav.SetCommand(decrease,0)
    local reduced=check('DAY',.95);assert(reduced<.95)
    click(side,'PNL',-1);eq(check('DAY',.95),reduced)
    click(side,'B3');eq(check('DAY',.95),reduced)
    turnBrt(.745);eq(position(),.745);assert(check('DAY',.95)<reduced)
    turnBrt(1);eq(check('DAY',.95),reduced)
    params[m..'UNFOLDED']=0;tick();turn(.45);turnBrt(.5);eq(position(),1);eq(check('DAY',.95),reduced)
    params[m..'UNFOLDED']=1;tick()
    params[m..'POWER']=0;tick();turn(.45);turnBrt(.5);eq(position(),1);check('OFF',.95)
    params[m..'POWER']=1;tick();eq(check('DAY',.95),reduced)
    params.AH6LTGP_INSTALLED=1;params[m..'TGP']=1;click(side,'B2')
    local calls=#rootCalls
    turn(.5);assert(check('DAY',.5)<reduced)
    turn(1);eq(check('DAY',1),1);eq(#rootCalls,calls)
    params.AH6LCAMERA_BRIGHTNESS=65;eq(position(),.65)
    turnBrt(.6);turnBrt(.55);turnBrt(.55)
    eq(#rootCalls,calls+4);eq(rootCalls[calls+1][1],3966);eq(rootCalls[calls+4][2],0)
    params.AH6LCAMERA_BRIGHTNESS=55;tick();eq(position(),.55)
    turnBrt(.655);eq(#rootCalls,calls+8);eq(rootCalls[calls+5][1],3967)
    eq(params[p..'BRT'],1);eq(check('DAY',1),1)
    local decreaseBrt=3915+(side-1)*5
    nav.SetCommand(decreaseBrt,1);nav.SetCommand(decreaseBrt,0)
    eq(rootCalls[calls+9][1],3966);eq(#rootCalls,calls+10)
    params[m..'TGP']=0;turnBrt(.25);eq(#rootCalls,calls+10);eq(params[p..'BRT'],1)
    params[m..'TGP']=0;params.AH6LTGP_INSTALLED=0;click(side,'B3');click(side,'PNL')
    eq(position(),1)
end

-- Idle stays unobstructed on every main page; input/clipboard readiness is NOT
-- gated by visibility, so the first character/paste still works while hidden.
for _,page in ipairs({'B1','B2','B3'})do
    click(1,page);tick();eq(params.AH6LMFK_SCRATCH_ACTIVE,0)
    eq(params.AH6LMFK_PILOT_STATUS,'');eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
end
typeText('A');tick();eq(params.AH6LMFK_SCRATCH_ACTIVE,1)
eq(params.AH6LMFK_PILOT_STATUS,'');eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
key('CLR');tick();eq(params.AH6LMFK_SCRATCH_ACTIVE,0);eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
key('DEL');tick();eq(params.AH6LMFK_SCRATCH_ACTIVE,1)
key('DEL');tick();eq(params.AH6LMFK_SCRATCH_ACTIVE,0);eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
params.DC_Bus_Voltage=0;tick();params.DC_Bus_Voltage=28;tick();tick()
eq(params.AH6LMFK_SCRATCH_ACTIVE,0);eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0) -- Idle power cycle is silent.

-- Characters are accepted before any field/page is selected; click drains queue.
typeText('ALPHA');newPoint(1);click(1,'L1');eq(frame(1,'FIELD1'),'ALPHA');eq(params.AH6LMFK_SCRATCH,'SP _')
eq(params.AH6LMFK_SCRATCH_ACTIVE,0);eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
click(1,'L1');eq(params.AH6LMFK_SCRATCH_ACTIVE,0);eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
typeText('13.5');click(1,'L2');eq(frame(1,'FIELD2'),'=13.5')
typeText('144.75');click(1,'L3');eq(frame(1,'FIELD3'),'=144.75')
typeText('120');key('RTN');tick();eq(frame(1,'FIELD4'),'---');contains(params.AH6LMFK_SCRATCH,'120')
click(1,'L4');eq(frame(1,'FIELD4'),'=120');eq(params.AH6LMFK_SCRATCH,'SP _')
eq(frame(1,'INIT_DATABASE'),'1 POINTS');click(1,'R5');eq(frame(1,'INIT_DATABASE'),'2 POINTS')

-- The other head can receive the same buffer, without exclusive focus.
typeText('BRAVO');newPoint(2);click(2,'L1');eq(frame(2,'FIELD1'),'BRAVO');eq(params.AH6LMFK_SCRATCH,'SP _')
typeText('999');click(2,'L2');eq(frame(2,'FIELD2'),'---');contains(params.AH6LMFK_SCRATCH,'999')
contains(params.AH6LMFK_COPILOT_STATUS,'-89.9 TO 89.9')
eq(params.AH6LMFK_SCRATCH_ACTIVE,1)
key('CLR');typeText('12');tick();eq(params.AH6LMFK_COPILOT_STATUS,'');eq(params.AH6LMFK_COPILOT_STATUS_VISIBLE,0)
click(2,'L2');eq(frame(2,'FIELD2'),'=12')
key('DEL');tick();eq(params.AH6LMFK_DELETE,1);eq(params.AH6LMFK_SCRATCH,'DEL');eq(params.AH6LMFK_COPILOT_STATUS_VISIBLE,0)
click(2,'L2');eq(frame(2,'FIELD2'),'---');eq(params.AH6LMFK_DELETE,0)
typeText('PERSIST');click(2,'B1');tick();contains(params.AH6LMFK_SCRATCH,'PERSIST')
click(2,'B2');tick();contains(params.AH6LMFK_SCRATCH,'PERSIST');eq(params.AH6LMFK_SCRATCH_AVAILABLE,1)
key('DEL');click(2,'B3');eq(params.AH6LMFK_DELETE,0)
key('DEL');tick();nav.SetCommand(layout.cancel_commands[2],1);eq(params.AH6LMFK_DELETE,0)

-- Actual FLT menu routing uses the same pad; no former ENT-submit/modal focus.
click(1,'B1');key('CLR');typeText('FLT');tick()
eq(params.AH6LMFK_SCRATCH,'SP FLT_');eq(params.AH6LMFK_PILOT_STATUS,'');eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
key('DEL');tick();eq(params.AH6LMFK_SCRATCH,'DEL');eq(params.AH6LMFK_PILOT_STATUS_VISIBLE,0)
key('CLR');tick()
click(1,'B1');click(1,'B4');click(1,'L2')
key('CLR');typeText('123');click(1,'L1');eq(params.AH6LSYS_RESERVE,'RSV 123.0 LB');eq(params.AH6LMFK_SCRATCH,'SP _')
key('DEL');click(1,'L1');eq(params.AH6LSYS_RESERVE,'RSV 0.0 LB');eq(params.AH6LMFK_DELETE,0)
typeText('30');key('RTN');tick();eq(params.AH6LSYS_RESERVE,'RSV 0.0 LB')
click(1,'L2');eq(params.AH6LSYS_RESERVE,'RSV 30.0 MIN');eq(params.AH6LMFK_SCRATCH,'SP _')
click(1,'B4');click(1,'L4');params.AH6LTGP_INSTALLED=1;params.AH6LCAMERA_LASER_CODE=1688
typeText('1687');local before=#rootCalls;click(1,'L1')
eq(#rootCalls,before+1);eq(rootCalls[#rootCalls][1],3991);eq(rootCalls[#rootCalls][2],1687)
key('DEL');click(1,'L1');eq(#rootCalls,before+1);eq(params.AH6LMFK_DELETE,0)

-- New monitoring pages are independently selected, with no flight/switch actions.
for side,name in ipairs({'PILOT','COPILOT'})do
    click(side,'B1');click(side,'B4');tick()
    eq(params['AH6LMFDL_'..name..'_R2'],'ELEC');eq(params['AH6LMFDL_'..name..'_R3'],'XMSN')
    for _,row in ipairs({{'R2',7},{'R3',8}})do
        click(side,'B4');click(side,row[1]);tick()
        eq(params['AH6LSYS_'..name..'_PAGE'],row[2])
        local calls=#rootCalls
        for _,keyName in ipairs({'L1','L2','L3','L4','L5','L6','R1','R2','R3','R4','R5','R6'})do
            click(side,keyName);eq(params['AH6LMFDL_'..name..'_'..keyName],'')
        end
        eq(#rootCalls,calls);eq(params['AH6LSYS_'..name..'_PAGE'],row[2])
    end
end

-- Actual native-like parameter coercion: keep '=' protection for legacy text,
-- but publish independent number/valid pairs for plain ELEC/XMSN numeric formats.
local monitor={FM_PHYSICS_REVISION=23,ELEC_MODEL_SCHEMA=1,ELEC_SAMPLE_SEQ=1,
    ELEC_SCHEMA=1,ELEC_VALID=1,DC_Bus_Voltage=28,AC_115_Bus_Voltage=115,
    AC_26_Bus_Voltage=26,Radio_Bus_Voltage=28,ELEC_BATTERY_CHARGE_PCT=90,
    ELEC_GENERATOR_SELECTED=1,ELEC_GENERATOR_ONLINE=1,ELEC_BATTERY_CONNECTED=1,
    AH6L_DMG_BATTERY_AVAILABLE=1,ELEC_EXTERNAL_AVAILABLE=0,ELEC_EXTERNAL_CONNECTED=0,
    ELEC_INVERTER_SELECTED=1,ELEC_LOAD_SCHEMA=1,ELEC_LOAD_VALID=1,
    ELEC_GENERATOR_VOLTAGE=28,ELEC_BATTERY_VOLTAGE=25.5,ELEC_EXTERNAL_VOLTAGE=0,
    ELEC_EST_GENERATOR_AMPS=25,ELEC_EST_BATTERY_AMPS=-5,ELEC_EST_EXTERNAL_AMPS=0,
    ELEC_EST_DC_AMPS=20,ELEC_EST_RADIO_AMPS=6,ELEC_EST_AC115_AMPS=.65,ELEC_EST_AC26_AMPS=1.5,
    EFM_NR_RPM=98,EFM_N2_RPM=105.1,
    ENG_THERMAL_SCHEMA=1,ENG_THERMAL_SEQ=1,ENG_THERMAL_VALID=1,ENG_THERMAL_OIL_QUANTITY=.37,
    ENG_OIL_SCHEMA=1,ENG_OIL_VALID=1,ENG_OIL_THERMAL_VALID=1,ENG_OIL_TEMPERATURE_C=-40,
    ENG_OIL_PRESSURE_PSI=120,ENG_OIL_QUALIFIED=1,ENG_OIL_LOW=0,
    XMSN_OIL_SCHEMA=1,XMSN_OIL_VALID=1,XMSN_OIL_PRESSURE_PSI=40,XMSN_OIL_TEMPERATURE_C=65,
    TAIL_OIL_TEMPERATURE_C=45,XMSN_OIL_LOW=0,XMSN_OIL_HOT=0,XMSN_OIL_QUANTITY=1,TAIL_OIL_QUANTITY=.5}
local savedMonitor={}
for key,value in pairs(monitor)do savedMonitor[key]=params[key];params[key]=value end
tick()
eq(params.AH6LSYS_ELEC_GEN_V,'=28.0') -- Existing text/native safety is not weakened.
eq(params.AH6LSYS_ELEC_GEN_V_NUM,28);eq(params.AH6LSYS_ELEC_GEN_V_VALID,1)
eq(params.AH6LSYS_ELEC_BATT_A_NUM,-5);eq(params.AH6LSYS_ELEC_BATT_A_VALID,1)
eq(params.AH6LSYS_ELEC_NOTE,'BATT 90% EST')
eq(params.AH6LSYS_XMSN_NR_CAUTION,0);eq(params.AH6LSYS_XMSN_N2_CAUTION,1)
eq(params.AH6LSYS_OIL_TABLE_ENGINE_P,'=120.0')
eq(params.AH6LSYS_OIL_TABLE_ENGINE_P_NUM,120);eq(params.AH6LSYS_OIL_TABLE_ENGINE_P_VALID,1)
eq(params.AH6LSYS_OIL_TABLE_ENGINE_T_NUM,-40);eq(params.AH6LSYS_OIL_TABLE_ENGINE_T_VALID,1)
eq(params.AH6LSYS_OIL_TABLE_ENGINE_Q_NUM,37);eq(params.AH6LSYS_OIL_TABLE_TAIL_P,'N/A')
for _,cell in ipairs({'ENGINE_P','ENGINE_T','ENGINE_Q','MAIN_P','MAIN_T','MAIN_Q','TAIL_T','TAIL_Q'})do
    eq(type(params['AH6LSYS_OIL_TABLE_'..cell..'_NUM']),'number')
    eq(params['AH6LSYS_OIL_TABLE_'..cell..'_VALID'],1)
end
params.XMSN_OIL_PRESSURE_PSI=0/0;tick()
eq(params.AH6LSYS_OIL_TABLE_MAIN_P_VALID,0);eq(params.AH6LSYS_OIL_TABLE_MAIN_P_NUM,0)
eq(params.AH6LSYS_OIL_TABLE_MAIN_T_VALID,1);eq(params.AH6LSYS_OIL_TABLE_MAIN_T_NUM,65)
for _,row in ipairs({'GEN','BATT','EXT','DC','RADIO','AC115','AC26'})do
    for _,column in ipairs({'V','A'})do eq(type(params['AH6LSYS_ELEC_'..row..'_'..column..'_NUM']),'number')end
end
params.ELEC_EST_DC_AMPS=0/0;tick()
eq(params.AH6LSYS_ELEC_DC_V_NUM,28);eq(params.AH6LSYS_ELEC_DC_V_VALID,1)
eq(params.AH6LSYS_ELEC_DC_A_NUM,0);eq(params.AH6LSYS_ELEC_DC_A_VALID,0)
for key in pairs(monitor)do params[key]=savedMonitor[key]end
tick()

-- Physical duplicate/packed press and independent release semantics stay intact.
key('CLR');tick();local k=keys.A;local seq=params.AH6LMFK_KEY_SEQ
producer.SetCommand(k.press,1);producer.SetCommand(k.press,1);eq(params.AH6LMFK_KEY_SEQ,seq+1)
producer.SetCommand(k.release,0);producer.SetCommand(k.press,100.375);eq(params.AH6LMFK_KEY_SEQ,seq+2)
producer.SetCommand(k.release,0);tick();eq(params.AH6LMFK_SCRATCH,'SP AA_')

-- Paste is opt-in, scratchpad scoped, atomic and never an implicit transfer.
key('CLR');tick();tick()
local token=bridge.AH6L_CLIPBOARD_CONTEXT('MFK');contains(token,'MFK:SP:')
assert(bridge.AH6L_CLIPBOARD_DELIVER('MFK',token,'Charlie'));tick();contains(params.AH6LMFK_SCRATCH,'CHARLIE')
eq(params.AH6LMFK_SCRATCH_ACTIVE,1)
newPoint(2);eq(frame(2,'FIELD1'),'---');click(2,'L1');eq(frame(2,'FIELD1'),'CHARLIE')
assert(not bridge.AH6L_CLIPBOARD_DELIVER('MFK',token,'STALE'))
key('CLR');tick();tick();token=bridge.AH6L_CLIPBOARD_CONTEXT('MFK')
assert(bridge.AH6L_CLIPBOARD_DELIVER('MFK',token,'LATE'));key('A');tick();eq(params.AH6LMFK_SCRATCH,'SP A_')
key('CLR');tick();tick();token=bridge.AH6L_CLIPBOARD_CONTEXT('MFK')
assert(bridge.AH6L_CLIPBOARD_DELIVER('MFK',token,string.rep('B',257)));tick();eq(params.AH6LMFK_SCRATCH,'SP _')
contains(params.AH6LMFK_COPILOT_STATUS,'MAX 256')
eq(params.AH6LMFK_SCRATCH_ACTIVE,0);eq(params.AH6LMFK_COPILOT_STATUS_VISIBLE,1) -- Error survives without blank pad.
local disabled=context(scripts,'DISABLED',false)
disabled.dofile(scripts..'MFDL/clipboard_device.lua');eq(disabled.AH6L_CLIPBOARD_CONTEXT('MFK'),'')
assert(not disabled.AH6L_CLIPBOARD_DELIVER('MFK',token,'NO'))

-- One visible head keeps the shared buffer. With neither available, discard it
-- and invalidate captured clipboard requests (including after power returns).
key('CLR');typeText('KEEP');tick();params.AH6LMFD_PILOT_UNFOLDED=0;tick();contains(params.AH6LMFK_SCRATCH,'KEEP')
token=bridge.AH6L_CLIPBOARD_CONTEXT('MFK');params.AH6LMFD_COPILOT_UNFOLDED=0
assert(bridge.AH6L_CLIPBOARD_DELIVER('MFK',token,'OLD'));tick()
eq(params.AH6LMFK_SCRATCH,'SP _');eq(params.AH6LMFK_SCRATCH_AVAILABLE,0);eq(params.AH6LMFK_AVAILABLE,1)
eq(bridge.AH6L_CLIPBOARD_CONTEXT('MFK'),'')
typeText('OFF');tick();params.AH6LMFD_COPILOT_UNFOLDED=1;tick();eq(params.AH6LMFK_SCRATCH,'SP _')
assert(not bridge.AH6L_CLIPBOARD_DELIVER('MFK',token,'OLD'))
key('CLR');typeText('POWER');tick();params.DC_Bus_Voltage=0;tick();eq(params.AH6LMFK_SCRATCH,'SP _')
eq(params.AH6LMFK_AVAILABLE,0);params.DC_Bus_Voltage=28;tick();tick()
newPoint(2)

-- Overflow, missing/torn/invalid packets and sequence rollback fail closed.
key('CLR');tick();typeText(string.rep('A',16));tick();contains(params.AH6LMFK_SCRATCH,string.rep('A',16))
key('CLR');tick();typeText(string.rep('B',17));click(2,'L1');eq(frame(2,'FIELD1'),'---');eq(params.AH6LMFK_SCRATCH,'SP _')
contains(params.AH6LMFK_COPILOT_STATUS,'INPUT LOST')
eq(params.AH6LMFK_SCRATCH_ACTIVE,0);eq(params.AH6LMFK_COPILOT_STATUS_VISIBLE,1)
key('CLR');typeText('RECOVER');click(2,'L1');eq(frame(2,'FIELD1'),'RECOVER')
key('A');local slot='AH6LMFK_Q'..((params.AH6LMFK_KEY_SEQ-1)%16+1)..'_'
params[slot..'SEQ']=-1;tick();eq(params.AH6LMFK_SCRATCH,'SP _')
contains(params.AH6LMFK_COPILOT_STATUS,'INPUT LOST')
key('CLR');tick();key('B');slot='AH6LMFK_Q'..((params.AH6LMFK_KEY_SEQ-1)%16+1)..'_'
params[slot..'KEY']='BOGUS';tick();contains(params.AH6LMFK_COPILOT_STATUS,'PACKET INVALID')
key('CLR');tick()

-- Real bezel routing drains search characters before SEARCH; no filter subpage.
params.AH6LMFD_PILOT_UNFOLDED=1;tick()
click(2,'B3');click(2,'R1');click(2,'L5');eq(frame(2,'PAGE_ID'),7)
contains(frame(2,'TARGET_NAME'),'2 FOUND')
typeText('ALPHA');click(2,'L5');eq(frame(2,'PAGE_ID'),7);contains(frame(2,'TARGET_NAME'),'FIND ALPHA')
contains(frame(2,'TARGET_NAME'),'1 FOUND');eq(params.AH6LMFK_SCRATCH_ACTIVE,0)
click(2,'R1');eq(frame(2,'PAGE_ID'),7);contains(frame(2,'TARGET_NAME'),'FILTER AIRPORT');contains(frame(2,'TARGET_NAME'),'FIND ALPHA')
click(2,'R1');eq(frame(2,'PAGE_ID'),7);contains(frame(2,'TARGET_NAME'),'0 FOUND')
click(2,'L5');contains(frame(2,'TARGET_NAME'),'FILTER HELIPORT');contains(frame(2,'TARGET_NAME'),'1 FOUND')
assert(not frame(2,'TARGET_NAME'):find('FIND',1,true))
typeText('BBBB');click(2,'L5');contains(frame(2,'TARGET_NAME'),'FIND BBBB');contains(frame(2,'ROW1'),'BBBB')
click(1,'B3');click(1,'R1');click(1,'L5');contains(frame(1,'TARGET_NAME'),'FILTER ALL');contains(frame(1,'TARGET_NAME'),'2 FOUND')
assert(not frame(1,'TARGET_NAME'):find('FIND',1,true))
-- Pull the complete kit with the bus live and a key held. Even a stale
-- display power sample must not permit hidden controls or clipboard input.
key('CLR');typeText('ABC');tick()
token=bridge.AH6L_CLIPBOARD_CONTEXT('MFK');contains(token,'MFK:SP:')
nav.SetCommand(layout.semantic_base+13,1)
producer.SetCommand(keys.A.press,1)
local events=params.AH6LMFK_KEY_SEQ
params.AH6L_AVIONICS_KIT=0
assert(not bridge.AH6L_CLIPBOARD_DELIVER('MFK',token,'STALE'))
tick();tick()
eq(params.AH6LMFK_AVAILABLE,0);eq(params.AH6LMFK_SCRATCH_ACTIVE,0)
local commands=#rootCalls
key('A');click(1,'B2');tick()
eq(params.AH6LMFK_KEY_SEQ,events);eq(#rootCalls,commands)
params.AH6L_AVIONICS_KIT=1;tick();tick()
key('A');tick();eq(params.AH6LMFK_KEY_SEQ,events+1)
eq(params.AH6LMFK_SCRATCH,'SP A_')
click(1,'B1');assert(#rootCalls>commands)
local current=params.AH6LMFK_KEY_SEQ;params.AH6LMFK_KEY_SEQ=current-1;tick();contains(params.AH6LMFK_COPILOT_STATUS,'INPUT CANCELLED')
params.AH6LMFK_KEY_SEQ=current;tick();params.AH6LMFK_KEY_SEQ=0/0;tick();contains(params.AH6LMFK_COPILOT_STATUS,'SEQUENCE INVALID')
eq(owners.AH6LMFK_AVAILABLE,'KEYPAD');eq(owners.AH6LMFK_SCRATCH_AVAILABLE,'NAV')
print('Actual MFK/NAV/clipboard Lua: queue ordering, two heads/all pages, paste tokens, power/fold and input faults passed')
