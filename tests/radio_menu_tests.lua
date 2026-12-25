-- Actual aircraft profiles and existing menu controller; native radio calls mocked.
-- No DCS binaries, personal profiles, microphone, VOIP or SRS are loaded.
local root=AH6L_TEST_ROOT or'./'
local scripts=root..'Cockpit/Scripts/'
local function eq(a,b)assert(a==b,tostring(a)..' ~= '..tostring(b))end
local function environment()
    local e=setmetatable({},{__index=_G});e._G=e
    e._=function(s)return s end
    e.dofile=function(path)return setfenv(assert(loadfile(path)),e)()end
    return e
end

-- Default callers/joysticks remain unassigned; only explicit keyboard opt-in
-- gets a default, with fresh tables so one caller cannot mutate another profile.
local binding=dofile(scripts..'Radios/Stock/bindings.lua')
local plain=binding.profile(function(s)return s end,19)
local keyboard=binding.profile(function(s)return s end,19,true)
eq(#plain,4);eq(#keyboard,4)
for i,row in ipairs(keyboard)do
    eq(row.down,4801+i);eq(row.value_down,1);eq(row.cockpit_device_id,19)
    assert(not row.up and not row.pressed and row.down~=4801)
    assert(not plain[i].combos)
    if i==1 then
        eq(row.combos[1].key,'\\');eq(row.combos[1].reformers[1],'RAlt')
    else assert(not row.combos)end
end
keyboard[1].combos[1].key='X'
eq(binding.profile(function(s)return s end,19,true)[1].combos[1].key,'\\')
eq(binding.profile(function(s)return s end,27,true)[1].cockpit_device_id,27)

local selectedAction
for _,kind in ipairs({'keyboard','joystick'})do
    local e=environment();e.folder=root..'Input/'..kind..'/'
    local common={down=90001,name='MOCK common communication menu',combos={{key='\\'}}}
    local other={down=90002,name='MOCK unrelated common action',combos={{key='F10'}}}
    e.external_profile=function(path)
        eq(path,'Config/Input/Aircrafts/common_'..kind..'_binding.lua')
        return{keyCommands={common,other},axisCommands={}}
    end
    e.defaultDeviceAssignmentFor=function()return{}end
    e.join=function(out,rows)for _,row in ipairs(rows)do out[#out+1]=row end end
    local profile=e.dofile(e.folder..'default.lua')
    eq(profile.keyCommands[1],common);eq(profile.keyCommands[2],other)
    eq(common.down,90001);eq(common.combos[1].key,'\\');assert(not common.combos[1].reformers)
    eq(other.combos[1].key,'F10')
    local actions,defaults={},0
    for _,row in ipairs(profile.keyCommands)do
        if row.down and row.down>=4802 and row.down<=4805 then
            assert(not actions[row.down],'Duplicate radio action');actions[row.down]=row
            eq(row.cockpit_device_id,e.devices.P_INTERCOM_PANEL);eq(row.value_down,1)
            assert(not row.up and not row.pressed)
        end
        for _,combo in ipairs(row.combos or{})do
            if combo.key=='\\'and combo.reformers and#combo.reformers==1 and combo.reformers[1]=='RAlt'then
                defaults=defaults+1;eq(row.down,4802)
            end
        end
    end
    for id=4802,4805 do assert(actions[id])end
    eq(actions[4802].name,'ATC/AI Radio Menu - Selected ICS Radio')
    eq(defaults,kind=='keyboard'and 1 or 0)
    for id=4803,4805 do assert(not actions[id].combos)end
    if kind=='keyboard'then selectedAction=actions[4802]else assert(not actions[4802].combos)end
end

-- Existing controller dispatches the selected radio through the same menu path.
-- Queue clickable selection to exercise its asynchronous confirmation guard.
local e=environment()
local params={Radio_Bus_Voltage=28}
local starts,stops,level=0,0,0
e.create_sound_host=function(_,kind)
    eq(kind,'HEADPHONES')
    return {create_sound=function(_,name)
        eq(name,'AH6L_ADFStatic')
        return {play_continue=function()starts=starts+1 end,stop=function()stops=stops+1 end,
            update=function(_,pitch,gain)eq(pitch,1);level=gain end}
    end}
end
local args,listeners,queued,menus,logs={},{},{},{},{}
local radios={[17]={on=true,hz=121.5e6},[18]={on=true,hz=251e6},[24]={on=true,hz=305e6}}
local selected,clock=0,0
local ops={version_gate=true,has_PTT_API=false,radio3_device_id=24,panel_input_version=1}
local input_calls=0
-- Synthetic opaque adapter tokens, deliberately NOT a host encoding fixture.
local adapterPress,adapterRelease=200.25,200.5
function ops.normalize_panel_input(command,value)
    input_calls=input_calls+1
    if value==adapterPress then return{accepted=true,value=1,reason='MOCK_ADAPTER_PRESS'}end
    if value==adapterRelease then return{accepted=true,value=0,reason='MOCK_ADAPTER_RELEASE'}end
    return{accepted=value==0 or value==1,value=value,reason='MOCK_SEMANTIC_INPUT'}
end
function ops.set_monitor_gain()return{dispatched=true}end
function ops.select_radio(id)selected=id;return{dispatched=true}end
function ops.open_menu()
    menus[#menus+1]=selected
    return{dispatched=true,radio1_actual_hz=radios[17].hz,radio2_actual_hz=radios[18].hz,radio3_actual_hz=radios[24].hz}
end
function ops.snapshot()return{status='MOCK',caller_id=19}end
function ops.read_signals()return{}end
e.package={loadlib=function(path,symbol)
    assert(path:find('RadioOps.dll',1,true));eq(symbol,'luaopen_RadioOps')
    return function()return ops end
end}
e.LockOn_Options={script_path=scripts,common_script_path='MOCK_COMMON/',init_conditions={birth_place='GROUND_HOT'}}
local realDofile=e.dofile
e.dofile=function(path)if path:sub(1,12)=='MOCK_COMMON/'then return end;return realDofile(path)end
e.log={INFO=3,write=function(_,_,text)logs[#logs+1]=text end}
e.make_default_activity=function()end
e.get_model_time=function()return clock end
e.get_param_handle=function(name)return{
    get=function()return params[name]or 0 end,set=function(_,v)params[name]=v end}end
local panel={}
function panel:listen_command(id)listeners[id]=true end
function panel:performClickableAction(command,value)queued[#queued+1]={command,value}end
e.GetSelf=function()return panel end
e.GetDevice=function(id)
    if id==0 then return{
        set_argument_value=function(_,arg,v)args[arg]=v end,
        get_argument_value=function(_,arg)return args[arg]or 0 end}end
    assert(radios[id],'Unexpected device '..tostring(id))
    -- GetDevice exposes the stock object's API, not another Lua state's proxy.
    local radio={is_on=function()return radios[id].on end}
    if not radios[id].missing_frequency then
        radio.get_commanded_frequency=function()
            if radios[id].read_error then error('MOCK frequency read failure')end
            return radios[id].hz
        end
    end
    return radio
end
e.dofile(scripts..'Radios/Stock/panel.lua')
local schema=e.dofile(scripts..'Radios/Stock/bridge_schema.lua')
eq(selectedAction.down,schema.command_menu)
assert(type(e.GetDevice(17).get_commanded_frequency)=='function'and e.GetDevice(17).get_frequency==nil)
local function drain()
    local pending=queued;queued={}
    for _,action in ipairs(pending)do e.SetCommand(action[1],action[2])end
end
local function choose(value)e.SetCommand(e.device_commands.P_ICS_Mode,value/7)end
local function menu()e.SetCommand(selectedAction.down,selectedAction.value_down)end
e.post_initialize();drain();e.update()
eq(starts,0)
params.ARC186_DF_NOISE=1;e.update();e.update()
eq(starts,1);assert(math.abs(level-.72)<1e-6)
params.ARC186_DF_NOISE=1/6;e.update();assert(math.abs(level-.12)<1e-6)
e.SetCommand(e.device_commands.P_ICS_MON1,0);e.update();eq(stops,1)
params.ARC182_DF_NOISE=1;params.ARC210_DF_NOISE=1;e.update();eq(starts,2);eq(level,.8)
params.ELEC_CB_INTERCOM_OPEN=1;e.update();eq(stops,2)
params.ELEC_CB_INTERCOM_OPEN=0;params.ARC182_DF_NOISE=0;params.ARC210_DF_NOISE=0
params.ARC186_DF_NOISE=0;e.SetCommand(e.device_commands.P_ICS_MON1,.9);e.update();eq(starts,2)
assert(listeners[schema.command_menu]);eq(selected,17)
menu();eq(#menus,1);eq(menus[1],17)
e.SetCommand(schema.command_menu,0);eq(#menus,1) -- No release-triggered second menu.
choose(3);menu();eq(menus[#menus],18)
choose(4);menu();eq(menus[#menus],24)
local count=#menus
choose(1);menu();count=count+1;eq(#menus,count);eq(menus[#menus],0)
assert(logs[#logs]:find('device_id=16',1,true)and logs[#logs]:find('frequency=0 ',1,true))
e.SetCommand(4802,0);eq(#menus,count) -- ICS opens once on press, not release.
choose(2);params.Radio_Bus_Voltage=20;menu();eq(#menus,count)
assert(logs[#logs]:find('RADIO_BUS_UNPOWERED',1,true))
params.Radio_Bus_Voltage=28;radios[17].on=false;menu();eq(#menus,count)
assert(logs[#logs]:find('reason=RADIO_OFF',1,true))
radios[17].on=true;radios[17].hz=110e6;menu();eq(#menus,count) -- ARC-186 receive-only.
assert(logs[#logs]:find('ARC186_RECEIVE_ONLY',1,true))
radios[17].hz=121.5e6;params.ARC186_DF_SELECTED=1;menu();eq(#menus,count)
assert(logs[#logs]:find('ARC186_RECEIVE_ONLY',1,true))
params.ARC186_DF_SELECTED=0;menu();eq(#menus,count+1)

-- Specific radio actions must wait for the actual selector callback, not open
-- immediately on the previously selected radio. Expired requests stay closed.
for _,row in ipairs({{schema.command_menu_radio2,18},{schema.command_menu_radio3,24},
    {schema.command_menu_radio1,17}})do
    count=#menus;e.SetCommand(row[1],1);e.update();eq(#menus,count)
    drain();e.update();eq(#menus,count+1);eq(menus[#menus],row[2])
end
count=#menus;e.SetCommand(schema.command_menu_radio2,1);clock=clock+2.1;e.update()
eq(#menus,count);assert(logs[#logs]:find('SELECTION_NOT_CONFIRMED',1,true));queued={}
eq(params.AH6L_PTT_HELD,0);eq(params.AH6L_PTT_ROUTED_DEVICE,0)
-- Both existing profile IDs and adapter-supplied states reach the actual panel;
-- no private host representation is implemented or emulated by this fixture.
choose(2);count=#menus
e.SetCommand(selectedAction.down,adapterPress);eq(#menus,count+1)
e.SetCommand(selectedAction.down,adapterRelease);eq(#menus,count+1)
for _,row in ipairs({{4803,17},{4804,18},{4805,24}})do
    count=#menus;e.SetCommand(row[1],adapterPress);eq(#menus,count)
    drain();e.update();eq(#menus,count+1);eq(menus[#menus],row[2])
    e.SetCommand(row[1],adapterRelease);drain();e.update();eq(#menus,count+1)
end
count=#menus;choose(2);params.Radio_Bus_Voltage=20
e.SetCommand(4802,adapterPress);eq(#menus,count)
params.Radio_Bus_Voltage=28;radios[17].on=false;e.SetCommand(4802,adapterPress);eq(#menus,count)
radios[17].on=true;radios[17].hz=110e6;e.SetCommand(4802,adapterPress);eq(#menus,count)
radios[17].hz=121.5e6;choose(1);e.SetCommand(4802,adapterPress);count=count+1;eq(#menus,count)
eq(menus[#menus],0);eq(params.AH6L_PTT_HELD,0);eq(params.AH6L_PTT_ROUTED_DEVICE,0)
e.SetCommand(4802,adapterRelease);eq(#menus,count)
for _,radio in pairs(radios)do radio.on=false end
e.SetCommand(4802,adapterPress);count=count+1;eq(#menus,count);eq(menus[#menus],0)
params.Radio_Bus_Voltage=20;e.SetCommand(4802,adapterPress);eq(#menus,count)
assert(logs[#logs]:find('INTERCOM_BUS_UNPOWERED',1,true))
params.Radio_Bus_Voltage=28
for _,radio in pairs(radios)do radio.on=true end
choose(2)
radios[17].missing_frequency=true;e.SetCommand(4802,adapterPress);eq(#menus,count)
assert(logs[#logs]:find('RADIO_FREQUENCY_API_MISSING',1,true))
radios[17].missing_frequency=false;radios[17].read_error=true;e.SetCommand(4802,adapterPress);eq(#menus,count)
assert(logs[#logs]:find('RADIO_READ_ERROR',1,true))
radios[17].read_error=false;radios[17].hz=0/0;e.SetCommand(4802,adapterPress);eq(#menus,count)
assert(logs[#logs]:find('ARC186_INVALID_CHANNEL',1,true))
radios[17].hz=121.5e6
local normalize=ops.normalize_panel_input
for _,bad in ipairs({false,{}, {accepted=false,value=1}, {accepted=true,value=adapterPress},
    {accepted=true,value=0/0}, {accepted=true,value=math.huge}, {accepted=true,value='1'}})do
    ops.normalize_panel_input=function()return bad end
    e.SetCommand(4802,adapterPress);eq(#menus,count)
end
ops.normalize_panel_input=function()error('MOCK adapter failure')end
e.SetCommand(4802,adapterPress);eq(#menus,count)
ops.normalize_panel_input=normalize
local calls=input_calls;choose(3);eq(input_calls,calls) -- Unrelated clickables bypass adapter.
choose(2);e.SetCommand(4801,adapterRelease);e.SetCommand(4801,adapterPress)
eq(params.AH6L_PTT_HELD,1);eq(params.AH6L_PTT_ROUTED_DEVICE,17)
e.SetCommand(4801,adapterRelease);eq(params.AH6L_PTT_HELD,0);eq(params.AH6L_PTT_ROUTED_DEVICE,0)
for i=1,40 do e.SetCommand(4802,adapterRelease)end
local reports=0
for _,line in ipairs(logs)do if line:find('phase=panel_input',1,true)then reports=reports+1 end end
eq(reports,32)
ops.panel_input_version=nil
local compatible,why=pcall(e.dofile,scripts..'Radios/Stock/panel.lua')
assert(not compatible and tostring(why):find('Matched radio panel input API required',1,true))
ops.panel_input_version=1;ops.normalize_panel_input=nil
compatible,why=pcall(e.dofile,scripts..'Radios/Stock/panel.lua')
assert(not compatible and tostring(why):find('Matched radio panel input API required',1,true))
ops.normalize_panel_input=normalize
for _,line in ipairs(logs)do
    assert(not line:find('native_voice_started=true',1,true),'Menu must not claim microphone transmission')
end
e.release()
print('PASS: retained keyboard/HOTAS identities, matched semantic input boundary, selected/queued radio routing, power/RX-only guards, invalid input and bounded logs (mock component; no native input/audio acceptance)')
