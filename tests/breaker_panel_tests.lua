-- Actual clickable definitions and electrical state owner; no DCS/native access.
local root=AH6L_TEST_ROOT or'./'
local scripts=root..'Cockpit/Scripts/'
local values,listeners,messages,logs={},{},{},{}
local env=setmetatable({LockOn_Options={script_path=scripts},class_type={BTN=1,TUMB=2,LEV=3}}, {__index=_G})
env.require=function(name)
    assert(name=='i_18n','Unexpected dependency '..name)
    return {translate=function(s)return s end}
end
env.get_param_handle=function(name)return {
    get=function()return values[name]or 0 end,set=function(_,v)values[name]=v end}end
env.print_message_to_user=function(s)messages[#messages+1]=s end
env.log={INFO=1,write=function(tag,level,text)logs[#logs+1]={tag=tag,level=level,text=text}end}
env.get_cockpit_draw_argument_value=function()return 0 end
env.dofile=function(path)return setfenv(assert(loadfile(path)),env)()end
env.dofile(scripts..'clickabledata.lua')
assert(env.use_pointer_name==true)
local panel=env.dofile(scripts..'Systems/BreakerPanel.lua')
local catalogue=env.dofile(scripts..'Systems/ElectricalCatalogue.lua')
local groups={};for i,name in ipairs(catalogue.names)do groups[name]=i end
local owner=env.dofile(scripts..'Systems/ElectricalRequests.lua')({listen_command=function(_,c)listeners[c]=true end})
owner:reset()
assert(#panel.rows==52)
local seen,arguments={},{}
local supported,unsupported=0,0
local function states()
    local out={};for _,name in ipairs(catalogue.names)do out[name]=values['ELEC_CB_'..name..'_OPEN']end
    return out
end
local function unchanged(before)
    for _,name in ipairs(catalogue.names)do assert(before[name]==values['ELEC_CB_'..name..'_OPEN'])end
end
-- Exercise actual press/stop definitions, not an invented zero-valued RMB press.
-- This checks our transport contract; DCS picking/delivery still needs native tests.
local function tap(click,side)
    local previousMessages,previousLogs=#messages,#logs
    assert(click.arg_value[side]~=0,'A mouse button needs a nonzero press payload')
    assert(owner:command(click.action[side],click.arg_value[side]))
    assert(#messages==previousMessages+1 and #logs==previousLogs+1)
    local afterPress=states()
    assert(owner:command(click.stop_action[side],click.stop_value[side]))
    unchanged(afterPress)
    assert(#messages==previousMessages+1 and #logs==previousLogs+1,'Release must not change state or emit feedback')
end
local commands={}
for i,row in ipairs(panel.rows)do
    assert(not seen[row.connector]);seen[row.connector]=true
    local click=assert(env.elements[row.connector])
    assert(click.arg_value[2]~=0,'RMB CLOSE must be a nonzero button press, not a zero/release payload')
    local command,closeCommand=panel.commandBase+i,panel.closeCommandBase+i
    assert(listeners[command]and listeners[closeCommand])
    local openRow,openState=panel.lookup(command);local closeRow,closeState=panel.lookup(closeCommand)
    assert(openRow==row and openState==1 and closeRow==row and closeState==0)
    assert(not commands[command]and not commands[closeCommand]);commands[command]=true;commands[closeCommand]=true
    assert(click.device==env.devices.EFM_HELPER)
    assert(click.action[1]==command and click.action[2]==closeCommand and command~=closeCommand)
    assert(click.class[1]==env.class_type.BTN and click.class[2]==env.class_type.BTN)
    assert(click.arg_value[1]==1 and click.arg_value[2]==1)
    assert(click.use_release_message[1]==true and click.use_release_message[2]==true)
    assert(click.stop_action[1]==command and click.stop_action[2]==closeCommand)
    assert(click.stop_value[1]==0 and click.stop_value[2]==0)
    assert(click.animated[1]==false and click.animated[2]==false and click.use_OBB==true)
    assert(not arguments[click.arg[1]]);arguments[click.arg[1]]=true
    assert(click.hint:find(row.label,1,true)and click.hint:find('no animation',1,true))
    if row.group then
        supported=supported+1
        local key='ELEC_CB_'..row.group..'_OPEN';local index=assert(groups[row.group])
        local before=states();tap(click,1);assert(values[key]==1)
        tap(click,1);assert(values[key]==1,'Repeated OPEN must not toggle')
        for _,name in ipairs(catalogue.names)do
            if name~=row.group then assert(values['ELEC_CB_'..name..'_OPEN']==before[name])end
        end
        for _,bad in ipairs({0,0/0,math.huge,-math.huge,-1,.5,2})do
            local original=states();local m,l=#messages,#logs
            assert(owner:command(command,bad)and owner:command(closeCommand,bad));unchanged(original)
            assert(#messages==m and #logs==l)
        end
        tap(click,2);assert(values[key]==0)
        assert(logs[#logs].tag=='AH6L_BREAKER'and logs[#logs].text:find('command='..closeCommand,1,true)
            and logs[#logs].text:find(row.group..' breaker CLOSED',1,true))
        tap(click,2);assert(values[key]==0,'Repeated CLOSE must not toggle')
        assert(owner:command(3500+index,1));assert(values[key]==1)
        tap(click,2);assert(values[key]==0,'Mouse closes keyboard OPEN state')
        assert(owner:command(3400+index,1));assert(owner:command(3400+index,0));assert(values[key]==1)
        tap(click,2);assert(values[key]==0)
        -- Neither release may undo a keyboard operation performed while held.
        assert(owner:command(command,1));assert(owner:command(3500+index,0))
        assert(owner:command(command,0));assert(values[key]==0)
        assert(owner:command(closeCommand,1));assert(owner:command(3500+index,1))
        assert(owner:command(closeCommand,0));assert(values[key]==1)
        -- Releasing overlapping mouse presses cannot undo the last explicit state.
        assert(owner:command(command,1));assert(owner:command(closeCommand,1))
        assert(owner:command(command,0));assert(owner:command(closeCommand,0));assert(values[key]==0)
        if row.shared then assert(click.hint:find('shared '..row.group,1,true))end
    else
        unsupported=unsupported+1;local before=states()
        tap(click,1);tap(click,2);unchanged(before)
        assert(messages[#messages]:find('no electrical effect',1,true))
        assert(click.hint:find('not independently modeled',1,true))
    end
end
assert(supported>0 and supported+unsupported==52)
assert(panel.lookup(3600)==nil and panel.lookup(3653)==nil and panel.lookup(3601.5)==nil)
assert(panel.lookup(3700)==nil and panel.lookup(3753)==nil and panel.lookup(3701.5)==nil)
assert(panel.lookup(0/0)==nil and panel.lookup(math.huge)==nil and panel.lookup('3601')==nil)
-- Shared clock and ICS labels deliberately operate the same aggregate backend.
for _,group in ipairs({'CLOCK','VIDS','INTERCOM'})do
    local rows={};for i,row in ipairs(panel.rows)do if row.group==group then rows[#rows+1]=i end end
    assert(#rows==2)
    owner:command(3600+rows[1],1);assert(values['ELEC_CB_'..group..'_OPEN']==1)
    owner:command(3700+rows[2],1);assert(values['ELEC_CB_'..group..'_OPEN']==0)
end
-- Logging is diagnostic only; absent/failing logging cannot defeat a breaker.
env.log=nil;owner:command(3601,1);owner:command(3701,1)
env.log={INFO=1,write=function()error('unavailable diagnostic sink')end}
assert(owner:command(3601,1)and owner:command(3701,1))
owner:reset();for _,state in pairs(states())do assert(state==0)end
assert(env.elements.PNT_17 and env.elements.PNT_154 and env.elements.PNT_123,'Old controls retained')
print('PASS: 52 nonzero OPEN/CLOSE press pairs, inert releases, shared keyboard state, diagnostics, unsupported no-ops and reset (not native picking acceptance)')
