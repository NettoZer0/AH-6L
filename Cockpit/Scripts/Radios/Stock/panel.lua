-- SPDX-License-Identifier: GPL-3.0-only
-- Qualified original controller/mixer/router path, without private test fixtures.
local root=LockOn_Options.script_path..'Radios/Stock/'
local loader=assert(package.loadlib(LockOn_Options.script_path..'../../bin/RadioOps.dll','luaopen_RadioOps'))
local ops=loader();assert(type(ops)=='table'and ops.version_gate==true and ops.has_PTT_API==false and ops.radio3_device_id==24,'Stock panel host/API gate refused')
assert(ops.panel_input_version==1 and type(ops.normalize_panel_input)=='function','Matched radio panel input API required')
local radios={17,18,24}
local arc186=dofile(LockOn_Options.script_path..'Radios/ARC186Band.lua')
local df186=get_param_handle('ARC186_DF_SELECTED')
local noise=dofile(LockOn_Options.script_path..'Radios/ADFNoise.lua')
local function audio(fn,...)
    local ok,err=pcall(fn,...)
    if not ok then
        -- An unavailable sound backend must not take down the radio router.
        pcall(noise.stop)
        noise=nil
        log.write('AH6L_DF',log.ERROR or 1,tostring(err))
    end
end
local schema=dofile(root..'bridge_schema.lua')
local ptt=dofile(root..'ptt_router.lua').new(function(action,id,reason)
    log.write('AH6L_PTT',log.INFO or 3,'phase=event action='..action..' device_id='..id..' reason='..reason..' native_voice_started=false')
end,radios)
local mixer=dofile(root..'mixer.lua').new(ops,function(mode)
    local id=mode==0 and 16 or radios[mode]or 0
    ptt:select(id);get_param_handle('AH6L_ICS_SELECTED_DEVICE'):set(id)
end,radios)
local original_device=GetDevice
GetDevice=function(id)if id==16 then return mixer end;return original_device(id)end
dofile(LockOn_Options.script_path..'Radios/IntercomPanel.lua')
make_default_activity(.1)
local original_post,original_update,original_command=post_initialize,update,SetCommand
local report=dofile(root..'report.lua')(ops)
local pending_menu
local input_reports=0
local function panel_input(command,value)
    local ok,result=pcall(ops.normalize_panel_input,command,value)
    local valid=ok and type(result)=='table'and result.accepted==true and(result.value==0 or result.value==1)
    if input_reports<32 then
        input_reports=input_reports+1
        local reason=ok and type(result)=='table'and result.reason or'INPUT_ADAPTER_ERROR'
        log.write('AH6L_STOCK_RADIO',log.INFO or 3,'phase=panel_input action='..command..' raw='..tostring(value)..
            ' accepted='..tostring(valid==true)..' logical='..tostring(valid and result.value or'INVALID')..
            ' reason='..tostring(reason)..' native_voice_started=false')
    end
    if valid then return result.value end
end
local function menu_record(id,result,reason)
    local field=id==17 and'radio1_actual_hz'or id==18 and'radio2_actual_hz'or id==24 and'radio3_actual_hz'
    local hz=field and type(result)=='table'and result[field]or 0
    log.write('AH6L_STOCK_RADIO',log.INFO or 3,'phase=menu_request device_id='..id..
        ' dispatched='..tostring(type(result)=='table'and result.dispatched==true)..' frequency='..tostring(hz)..
        ' reason='..(reason or'REQUESTED')..' native_voice_started=false')
end
local unavailable={}
local function availability()
    for _,id in ipairs(radios)do
        local ok,on,reason=pcall(function()
            local radio=original_device(id)
            if RadioBusVoltage:get()<=20 then return false,'RADIO_BUS_UNPOWERED' end
            if not radio:is_on()then return false,'RADIO_OFF' end
            if id==17 then
                -- GetDevice returns the stock API, not the radio Lua state's proxy.
                if type(radio.get_commanded_frequency)~='function'then return false,'RADIO_FREQUENCY_API_MISSING' end
                local hz,_,tx=arc186.channel(radio:get_commanded_frequency())
                if not hz then return false,'ARC186_INVALID_CHANNEL' end
                if not tx or df186:get()==1 then return false,'ARC186_RECEIVE_ONLY' end
            end
            return true
        end)
        ptt:availability(id,ok and on==true)
        unavailable[id]=not ok and'RADIO_READ_ERROR'or reason
    end
    local powered=RadioBusVoltage:get()>20
    ptt:availability(16,powered)
    unavailable[16]=not powered and'INTERCOM_BUS_UNPOWERED'or nil
end
local bridge_ok=false
local function publish(alive)
    local state=mixer:snapshot();local a=schema.args;local panel=original_device(0)
    if not panel or type(panel)=='number'then return end
    panel:set_argument_value(a.schema,0)
    local values={heartbeat=(get_model_time()%60)/60,selected=(state.mode<=3 and state.mode or 4)/4,
        ptt=alive and ptt.owner~=0 and 1 or 0,owner=ptt.owner==16 and 0 or ptt.owner==17 and .25 or ptt.owner==18 and .5 or ptt.owner==24 and .75 or 1,
        master=state.master,monitor1=state.monitor1,monitor2=state.monitor2,monitor3=state.monitor3,
        ready=alive and RadioBusVoltage:get()>20 and 1 or 0,release_required=ptt.release_required and 1 or 0}
    bridge_ok=true
    for key,value in pairs(values)do
        panel:set_argument_value(a[key],value);local read=panel:get_argument_value(a[key])
        bridge_ok=bridge_ok and type(read)=='number'and math.abs(read-value)<.0001
    end
    local published=alive and bridge_ok and schema.version or 0
    panel:set_argument_value(a.schema,published)
    bridge_ok=bridge_ok and math.abs(panel:get_argument_value(a.schema)-published)<.0001
    get_param_handle('AH6L_PTT_ROUTED_DEVICE'):set(ptt.owner)
    get_param_handle('AH6L_PTT_HELD'):set(ptt.held and 1 or 0)
end
local function state_record(phase)
    log.write('AH6L_PTT',log.INFO or 3,'phase='..phase..' owner='..ptt.owner..' selected='..ptt.selected..
        ' held='..tostring(ptt.held)..' release_required='..tostring(ptt.release_required)..' starts='..ptt.starts..
        ' stops='..ptt.stops..' bridge_ok='..tostring(bridge_ok)..' native_voice_started=false')
end
local ticks=0
report('observer_script_loaded','stock_runtime_panel')
function post_initialize()
    original_post();report('observer_post_initialize','stock_runtime_panel')
    if noise then audio(noise.initialize) end
    dev:listen_command(schema.command_ptt);dev:listen_command(schema.command_menu)
    dev:listen_command(schema.command_menu_radio1);dev:listen_command(schema.command_menu_radio2)
    dev:listen_command(schema.command_menu_radio3)
    availability();publish(true);state_record('initialized')
end
function update()
    local powered=RadioBusVoltage:get()>20
    mixer:set_power(powered)
    if noise then audio(noise.update,mixer:snapshot(),powered) end
    original_update();ticks=ticks+1;availability();publish(true)
    if pending_menu then
        local id=pending_menu.id
        if ptt.selected==id then
            if ptt.available[id]then menu_record(id,ops.open_menu())else menu_record(id,nil,unavailable[id]or'RADIO_UNAVAILABLE')end
            pending_menu=nil
        elseif get_model_time()>pending_menu.deadline then
            menu_record(id,nil,'SELECTION_NOT_CONFIRMED');pending_menu=nil
        end
    end
    if ticks==1 or ticks==10 or ticks==100 or ticks==300 then
        report('observer_update_'..ticks,'stock_runtime_panel');state_record('sample')
    end
end
function SetCommand(command,value)
    if command==schema.command_ptt or command==schema.command_menu or command==schema.command_menu_radio1 or
        command==schema.command_menu_radio2 or command==schema.command_menu_radio3 then
        -- The matched component supplies semantic button states. Keep existing
        -- input identities/custom bindings; no host representation belongs here.
        value=panel_input(command,value)
        if value==nil then return end
    end
    if command==schema.command_ptt then
        availability()
        if value==1 then ptt:press()elseif value==0 then ptt:release()else return end
        publish(true);state_record('input')
    elseif command==schema.command_menu then
        if value==1 then
            if ptt.selected~=16 and ptt.selected~=17 and ptt.selected~=18 and ptt.selected~=24 then
                menu_record(0,nil,'NO_RADIO_SELECTED');return
            end
            availability()
            pending_menu=nil
            if ptt.available[ptt.selected]then menu_record(ptt.selected,ops.open_menu())else menu_record(ptt.selected,nil,unavailable[ptt.selected]or'RADIO_UNAVAILABLE')end
        end
    elseif command==schema.command_menu_radio1 or command==schema.command_menu_radio2 or command==schema.command_menu_radio3 then
        if value~=1 then return end
        local id=command==schema.command_menu_radio1 and 17 or command==schema.command_menu_radio2 and 18 or 24
        pending_menu={id=id,deadline=get_model_time()+2}
        -- Clickable dispatch is queued. Wait for its actual selection callback
        -- before opening the menu; otherwise it could use the previous radio.
        dev:performClickableAction(device_commands.P_ICS_Mode,(id==17 and 2 or id==18 and 3 or 4)/7)
    else return original_command(command,value)end
end
function release()
    if noise then audio(noise.stop) end
    pending_menu=nil;ptt:shutdown();state_record('released');pcall(publish,false)
end
need_to_be_closed=false
