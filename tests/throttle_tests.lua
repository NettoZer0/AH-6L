-- Actual Lua controller/helper and input profiles, with mocked DCS delivery.
-- No simulator, hardware, private profiles or native binaries are loaded.
local root=AH6L_TEST_ROOT or './'
package.preload.i_18n=function() return {translate=function(s) return s end} end
local function close(a,b) assert(math.abs(a-b)<1e-8, tostring(a)..' ~= '..tostring(b)) end

local function scenario(birth, idleOption)
    LockOn_Options={script_path=root..'Cockpit/Scripts/',init_conditions={birth_place=birth}}
    class_type={BTN=1,TUMB=2,LEV=3,MOVABLE_LEV=4}
    dofile(LockOn_Options.script_path..'clickabledata.lua')
    assert(Keys.throttleAxis==10020 and Keys.ThrottleCutoff==10003)
    assert(Keys.RotorBrakeToggle==10027)
    assert(Keys.throttleCutoffAxis==10028 and Keys.ThrottleCutoffHold==10029)
    assert(device_commands.throttle==3023 and device_commands.throttleIdleCutoff==3022)
    local args,packets,listeners,params={},{},{},{}
    local helper={}
    local depth=0
    function helper:listen_command(id) listeners[id]=true end
    function helper:listen_event() end
    function helper:performClickableAction(id,value)
        depth=depth+1;assert(depth<8,'Recursive clickable loop')
        if id==device_commands.throttle then args[154]=value end
        if id==device_commands.throttleIdleCutoff then args[155]=value end
        -- Exercise synchronous re-entry, unlike a simple animation-only mock.
        SetCommand(id,value)
        depth=depth-1
    end
    GetSelf=function() return helper end
    GetDevice=function() error('Unexpected other device') end
    get_cockpit_draw_argument_value=function(arg) return args[arg] or 0 end
    get_param_handle=function(name) return {
        get=function() return params[name] or 0 end,
        set=function(_,v) params[name]=v end} end
    get_plugin_option_value=function(_,name)
        if name=='throttleCutoffIdlePosition' then
            if idleOption=='THROW' then error('Option unavailable') end
            return idleOption
        end
        return 0
    end
    make_default_activity=function() end
    set_aircraft_draw_argument_value=function() end
    get_clickable_element_reference=function() return {update=function() end} end
    dispatch_action=function(device,id,value)
        assert(device==nil and type(value)=='number' and value==value)
        if id==device_commands.throttle then assert(value>=-1 and value<=1) end
        packets[#packets+1]={id,value}
    end
    dofile(LockOn_Options.script_path..'Systems/EFM_Helper.lua')
    post_initialize()
    assert(#packets==0,'Startup must not replay/dispatch hardware throttle or hold')
    assert(args[154]==(birth=='GROUND_COLD' and -1 or 1))
    assert(args[155]==(birth=='GROUND_COLD' and 1 or 0))
    assert(listeners[Keys.throttleAxis] and listeners[Keys.throttleCutoffAxis] and listeners[Keys.ThrottleCutoffHold])
    local function send(id,value) SetCommand(id,value) end
    local function lastThrottle()
        for i=#packets,1,-1 do
            if packets[i][1]==device_commands.throttle then return packets[i][2] end
        end
        error('No throttle packet')
    end
    return {args=args,packets=packets,send=send,lastThrottle=lastThrottle,helper=helper}
end

-- Original axis ID, direction, bounds and every intermediate value stay intact.
for _,birth in ipairs({'GROUND_COLD','GROUND_HOT','AIR_HOT'}) do
    local h=scenario(birth,15)
    for i=0,200 do
        local value=-1+i/100
        local n=#h.packets;h.send(Keys.throttleAxis,value)
        close(h.args[154],(1-value)/2);close(h.lastThrottle(),(1-value)/2)
        local throttlePackets=0
        for j=n+1,#h.packets do if h.packets[j][1]==device_commands.throttle then throttlePackets=throttlePackets+1 end end
        assert(throttlePackets==1,'Exactly one engine/fuel throttle dispatch per axis sample')
    end
    h.send(Keys.throttleAxis,2);close(h.lastThrottle(),0)
    h.send(Keys.throttleAxis,-2);close(h.lastThrottle(),1)
end

-- Hot start: closed axis cannot cut fuel until the stop is deliberately released.
local h=scenario('GROUND_HOT',15)
h.send(Keys.throttleCutoffAxis,1);close(h.lastThrottle(),0);assert(h.args[155]==0)
h.send(Keys.ThrottleCutoffHold,1);close(h.lastThrottle(),-1);assert(h.args[155]==1)
h.send(Keys.ThrottleCutoffHold,0);close(h.lastThrottle(),-1);assert(h.args[155]==1)
h.send(Keys.ThrottleCutoff,1);assert(h.args[155]==1,'Cannot lock stop below idle')
h.send(Keys.throttleCutoffAxis,.7);close(h.lastThrottle(),0)
h.send(Keys.throttleCutoffAxis,.6);assert(h.lastThrottle()>0 and h.args[155]==0)
h.send(Keys.throttleCutoffAxis,1);close(h.lastThrottle(),0)
h.send(Keys.ThrottleCutoff,1);close(h.lastThrottle(),-1) -- stationary axis responds to toggle too

-- Hold keeps the stop released above idle; release at idle/open locks it.
h.send(Keys.ThrottleCutoffHold,1)
h.send(Keys.throttleCutoffAxis,-1);close(h.lastThrottle(),1);assert(h.args[155]==1)
h.send(Keys.ThrottleCutoffHold,0);assert(h.args[155]==0)
h.send(Keys.ThrottleCutoffHold,1)
h.send(Keys.throttleCutoffAxis,.7);close(h.lastThrottle(),0)
h.send(Keys.ThrottleCutoffHold,0);assert(h.args[155]==0)

-- Mouse/keyboard/legacy axis input takes ownership; later stop/hold changes must
-- not replay a stale cached cutoff-axis position over the pilot's manual input.
for _,mode in ipairs({'mouse','keyboard','legacy'}) do
    h=scenario('GROUND_HOT',15)
    h.send(Keys.throttleCutoffAxis,1);close(h.lastThrottle(),0)
    if mode=='mouse' then h.helper:performClickableAction(device_commands.throttle,.5)
    elseif mode=='keyboard' then h.send(Keys.ThrottleIncrease,1)
    else h.send(Keys.throttleAxis,0) end
    local expected=h.args[154]
    h.send(Keys.ThrottleCutoffHold,1);close(h.args[154],expected)
    h.send(Keys.ThrottleCutoffHold,0);close(h.args[154],expected)
end

-- Legacy keyboard and direct mouse cannot bypass the locked idle stop.
h=scenario('GROUND_HOT',15)
h.send(Keys.throttleAxis,1);h.send(Keys.ThrottleDecrease,1);close(h.lastThrottle(),0)
h.helper:performClickableAction(device_commands.throttle,-1);close(h.lastThrottle(),0)
h.send(Keys.ThrottleCutoffHold,1)
h.send(Keys.ThrottleDecrease,1);assert(h.lastThrottle()<0)
h.helper:performClickableAction(device_commands.throttle,-1);close(h.args[154],-1)
h.helper:performClickableAction(device_commands.throttleIdleCutoff,0);assert(h.args[155]==1)
h.helper:performClickableAction(device_commands.throttle,.5);assert(h.args[155]==1) -- still held
h.send(Keys.ThrottleCutoffHold,0);assert(h.args[155]==0)

-- New axis is continuous/monotonic across a configurable detent, all startup types.
for _,percent in ipairs({1,10,15,25,50,90}) do
    h=scenario('GROUND_COLD',percent)
    h.send(Keys.ThrottleCutoffHold,1)
    local previous=-2
    for i=0,400 do
        local position=i/400
        h.send(Keys.throttleCutoffAxis,1-2*position)
        local expected=position<percent/100 and position/(percent/100)-1
            or (position-percent/100)/(1-percent/100)
        close(h.lastThrottle(),expected)
        assert(h.lastThrottle()>=previous-1e-9)
        previous=h.lastThrottle()
    end
    h.send(Keys.throttleCutoffAxis,1-2*percent/100);close(h.lastThrottle(),0)
    h.send(Keys.throttleCutoffAxis,2);close(h.lastThrottle(),-1)
    h.send(Keys.throttleCutoffAxis,-2);close(h.lastThrottle(),1)
end
for _,option in ipairs({'15','15,0','bad','THROW',0,100,math.huge,-math.huge,0/0,false,true,{}}) do
    h=scenario('GROUND_COLD',option)
    h.send(Keys.ThrottleCutoffHold,1)
    h.send(Keys.throttleCutoffAxis,.7);close(h.lastThrottle(),0)
end
h=scenario('GROUND_COLD',nil)
h.send(Keys.throttleCutoffAxis,.7);close(h.lastThrottle(),0)
h=scenario('GROUND_COLD','25,5')
h.send(Keys.throttleCutoffAxis,.49);close(h.lastThrottle(),0)

-- Invalid axis samples are ignored; invalid hold release cannot leave hold active.
h=scenario('GROUND_HOT',15)
h.send(Keys.throttleCutoffAxis,0)
for _,value in ipairs({0/0,math.huge,-math.huge,'0'}) do
    local count=#h.packets
    h.send(Keys.throttleAxis,value);h.send(Keys.throttleCutoffAxis,value)
    assert(#h.packets==count)
end
h.send(Keys.ThrottleCutoffHold,1);assert(h.args[155]==1)
h.send(Keys.ThrottleCutoffHold,0/0);assert(h.args[155]==0)
h.send(Keys.throttleCutoffAxis,1);close(h.lastThrottle(),0)

-- Mission re-initialization clears held/cached input without native packets.
h.send(Keys.ThrottleCutoffHold,1);close(h.lastThrottle(),-1)
local count=#h.packets
LockOn_Options.init_conditions.birth_place='GROUND_HOT';post_initialize()
assert(#h.packets==count and h.args[154]==1 and h.args[155]==0)
h.send(Keys.throttleCutoffAxis,1);close(h.lastThrottle(),0)

-- Both real profiles expose the hold binding without default personal assignments.
for _,kind in ipairs({'keyboard','joystick'}) do
    folder=root..'Input/'..kind..'/'
    external_profile=function() return {keyCommands={},axisCommands={}} end
    defaultDeviceAssignmentFor=function() return {} end
    join=function(target,values) for _,v in ipairs(values) do target[#target+1]=v end end
    _=function(s) return s end
    local profile=dofile(folder..'default.lua')
    local holds,oldAxes,newAxes=0,0,0
    for _,row in ipairs(profile.keyCommands) do
        if row.name=='Throttle Idle Stop - Hold' then
            assert(row.down==Keys.ThrottleCutoffHold and row.up==row.down)
            assert(row.value_down==1 and row.value_up==0 and not row.combos)
            holds=holds+1
        end
    end
    for _,row in ipairs(profile.axisCommands) do
        if row.name=='Throttle' then assert(row.action==Keys.throttleAxis);oldAxes=oldAxes+1 end
        if row.name=='Throttle including cutoff' then
            assert(row.action==Keys.throttleCutoffAxis and not row.combos);newAxes=newAxes+1
        end
    end
    assert(holds==1)
    if kind=='joystick' then assert(oldAxes==1 and newAxes==1) end
end
print('PASS: separate cutoff axis, unchanged legacy mapping/IDs, idle stop/hold, re-entry, manual ownership, detent options, invalid inputs, startup and actual profiles')
