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
    assert(Keys.ThrottleCutoffBypass==10030)
    assert(device_commands.throttle==3023 and device_commands.throttleIdleCutoff==3022)
    local args,packets,listeners,params,messages={},{},{},{},{}
    print_message_to_user=function(text) messages[#messages+1]=text end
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
    assert(#packets==0,'Startup must not replay/dispatch hardware throttle input')
    assert(args[154]==(birth=='GROUND_COLD' and -1 or 1))
    assert(args[155]==(birth=='GROUND_COLD' and 1 or 0))
    assert(listeners[Keys.throttleAxis] and listeners[Keys.throttleCutoffAxis])
    assert(listeners[Keys.ThrottleCutoffHold],'Optional hold must be registered')
    assert(not listeners[Keys.ThrottleCutoffBypass] and #messages==0,'Retired bypass must be ignored')
    local function send(id,value) SetCommand(id,value) end
    local function lastThrottle()
        for i=#packets,1,-1 do
            if packets[i][1]==device_commands.throttle then return packets[i][2] end
        end
        error('No throttle packet')
    end
    return {args=args,packets=packets,send=send,lastThrottle=lastThrottle,helper=helper,messages=messages}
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

-- Regression: releasing the stop with the lever still just ABOVE idle must
-- survive replay of that sample and the downward approach through idle. The
-- old code re-locked on every positive sample, making shutdown impossible.
for _,birth in ipairs({'GROUND_COLD','GROUND_HOT','AIR_HOT'})do
for _,percent in ipairs({1,10,15,25,37.5,50,90})do
for _,release in ipairs({'End','mouse','binding'})do
    local r=scenario(birth,percent);local idle=percent/100
    r.send(Keys.throttleCutoffAxis,1-2*(idle+.05));assert(r.args[155]==0)
    if release=='End'then r.send(Keys.ThrottleCutoff,1)
    elseif release=='mouse'then r.helper:performClickableAction(device_commands.throttleIdleCutoff,1)
    else
        local catalogue=dofile(LockOn_Options.script_path..'CockpitBindings.lua')
        local releaseAction
        for _,a in ipairs(catalogue.actions())do
            if a.control.command=='throttleIdleCutoff'and a.operation=='set'and a.value==1 then releaseAction=a.id end
        end
        assert(releaseAction);r.send(releaseAction,1)
    end
    assert(r.args[155]==1,'Opening idle stop above idle was immediately cancelled: '..release)
    for _,position in ipairs({idle+.05,idle+.049,idle+.05,idle+.001,idle,idle*.5,0})do
        r.send(Keys.throttleCutoffAxis,1-2*position)
        assert(r.args[155]==1,'Downward/unchanged axis sample re-locked the open stop')
    end
    close(r.lastThrottle(),-1)
    r.send(Keys.throttleCutoffAxis,1-2*idle);close(r.lastThrottle(),0)
    assert(r.args[155]==0,'Returning FROM cutoff TO idle must re-engage the stop')
    r.send(Keys.throttleCutoffAxis,1);close(r.lastThrottle(),0)
    r.send(Keys.ThrottleCutoff,1);close(r.lastThrottle(),-1)
    r.send(Keys.throttleCutoffAxis,1-2*(idle+.05));assert(r.args[155]==0)
    r.send(Keys.ThrottleCutoff,1);assert(r.args[155]==1)
    r.send(Keys.ThrottleCutoff,1);assert(r.args[155]==0,'Manual closing above idle remains available')
    r.send(Keys.throttleCutoffAxis,1);close(r.lastThrottle(),0)
end
end
end

-- Hot start: closed axis cannot cut fuel until the stop is deliberately released.
local h=scenario('GROUND_HOT',15)
h.send(Keys.throttleCutoffAxis,1);close(h.lastThrottle(),0);assert(h.args[155]==0)
h.send(Keys.ThrottleCutoff,1);close(h.lastThrottle(),-1);assert(h.args[155]==1)
h.send(Keys.ThrottleCutoff,1);assert(h.args[155]==1,'Cannot lock stop below idle')
h.send(Keys.throttleCutoffAxis,.7);close(h.lastThrottle(),0)
h.send(Keys.throttleCutoffAxis,.6);assert(h.lastThrottle()>0 and h.args[155]==0)
h.send(Keys.throttleCutoffAxis,1);close(h.lastThrottle(),0)
h.send(Keys.ThrottleCutoff,1);close(h.lastThrottle(),-1) -- stationary axis responds to toggle too

-- A stale saved bypass-toggle assignment cannot unlock or hold open the stop.
local count=#h.packets
h.send(Keys.ThrottleCutoffBypass,1);h.send(Keys.ThrottleCutoffBypass,0)
assert(#h.packets==count and h.args[155]==1)
h.send(Keys.throttleCutoffAxis,-1);close(h.lastThrottle(),1);assert(h.args[155]==0)
count=#h.packets
h.send(Keys.ThrottleCutoffBypass,1);assert(#h.packets==count and h.args[155]==0)
h.send(Keys.throttleCutoffAxis,1);close(h.lastThrottle(),0)
h.send(Keys.ThrottleCutoffBypass,0);close(h.lastThrottle(),0);assert(h.args[155]==0)

-- Mouse/keyboard/legacy axis input takes ownership; later stop toggles must
-- not replay a stale cached cutoff-axis position over the pilot's manual input.
for _,mode in ipairs({'mouse','keyboard','legacy'}) do
    h=scenario('GROUND_HOT',15)
    h.send(Keys.throttleCutoffAxis,1);close(h.lastThrottle(),0)
    if mode=='mouse' then h.helper:performClickableAction(device_commands.throttle,.5)
    elseif mode=='keyboard' then h.send(Keys.ThrottleIncrease,1)
    else h.send(Keys.throttleAxis,0) end
    local expected=h.args[154]
    h.send(Keys.ThrottleCutoff,1);close(h.args[154],expected)
    h.send(Keys.ThrottleCutoff,1);close(h.args[154],expected)
end

-- Legacy keyboard and direct mouse cannot bypass the locked idle stop.
h=scenario('GROUND_HOT',15)
h.send(Keys.throttleAxis,1);h.send(Keys.ThrottleDecrease,1);close(h.lastThrottle(),0)
h.helper:performClickableAction(device_commands.throttle,-1);close(h.lastThrottle(),0)
h.send(Keys.ThrottleCutoff,1)
h.send(Keys.ThrottleDecrease,1);assert(h.lastThrottle()<0)
h.helper:performClickableAction(device_commands.throttle,-1);close(h.args[154],-1)
h.helper:performClickableAction(device_commands.throttleIdleCutoff,0);assert(h.args[155]==1)
h.helper:performClickableAction(device_commands.throttle,.5);assert(h.args[155]==0) -- automatic stop re-entry

-- New axis is continuous/monotonic across a configurable detent, all startup types.
for _,birth in ipairs({'GROUND_COLD','GROUND_HOT','AIR_HOT'}) do
for _,percent in ipairs({1,10,15,25,37.5,50,90}) do
    h=scenario(birth,percent)
    if birth~='GROUND_COLD' then h.send(Keys.ThrottleCutoff,1) end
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
    h.send(Keys.ThrottleCutoff,1) -- re-open after advancing into the normal range
    h.send(Keys.throttleCutoffAxis,2);close(h.lastThrottle(),-1)
    h.send(Keys.throttleCutoffAxis,-2);close(h.lastThrottle(),1)
end
end
for _,option in ipairs({'bad','THROW',0,100,math.huge,-math.huge,0/0,false,true,{}}) do
    h=scenario('GROUND_COLD',option)
    h.send(Keys.throttleCutoffAxis,.7);close(h.lastThrottle(),-.6)
    h.send(Keys.throttleCutoffAxis,.25);close(h.lastThrottle(),0)
end
h=scenario('GROUND_COLD',nil)
h.send(Keys.throttleCutoffAxis,.25);close(h.lastThrottle(),0)
-- Valid saved/custom values, including the old default, must not be migrated.
for _,option in ipairs({15,'15','15,0'})do
    h=scenario('GROUND_COLD',option)
    h.send(Keys.throttleCutoffAxis,.7);close(h.lastThrottle(),0)
end
for _,option in ipairs({37.5,'37.5','37,5'})do
    h=scenario('GROUND_COLD',option)
    h.send(Keys.throttleCutoffAxis,.25);close(h.lastThrottle(),0)
end
h=scenario('GROUND_COLD','25,5')
h.send(Keys.throttleCutoffAxis,.49);close(h.lastThrottle(),0)

-- Default mapping matches the existing grip's 60-degree / 100-degree spans.
-- Check numeric angular proportions, not native rendering/interpolation or RPM.
h=scenario('GROUND_COLD',nil)
for i=0,160 do
    local position=i/160
    h.send(Keys.throttleCutoffAxis,1-2*position)
    local value=h.lastThrottle()
    local degrees=value<0 and 60*(value+1)or 60+100*value
    close(degrees,160*position)
end

-- Invalid axis and retired-button samples cannot move the throttle or stop.
h=scenario('GROUND_HOT',15)
h.send(Keys.throttleCutoffAxis,0)
for _,value in ipairs({0/0,math.huge,-math.huge,'0'}) do
    local count=#h.packets
    h.send(Keys.throttleAxis,value);h.send(Keys.throttleCutoffAxis,value)
    assert(#h.packets==count)
end
count=#h.packets
for _,value in ipairs({1,0,0/0,math.huge,-math.huge,'1'})do h.send(Keys.ThrottleCutoffBypass,value)end
assert(#h.packets==count and h.args[155]==0)
h.send(Keys.throttleCutoffAxis,1);close(h.lastThrottle(),0)

-- Mission re-initialization clears cached input without native packets.
h.send(Keys.ThrottleCutoff,1);close(h.lastThrottle(),-1)
count=#h.packets
LockOn_Options.init_conditions.birth_place='GROUND_HOT';post_initialize()
assert(#h.packets==count and h.args[154]==1 and h.args[155]==0)
h.send(Keys.throttleCutoffAxis,1);close(h.lastThrottle(),0)

-- Optional hold: every startup type/detent keeps its original mapping, but the
-- stop stays released through repeated cutoff->idle->full crossings while pressed.
for _,birth in ipairs({'GROUND_COLD','GROUND_HOT','AIR_HOT'})do
for _,percent in ipairs({1,15,37.5,50,90})do
    local r=scenario(birth,percent);local idle=percent/100
    r.send(Keys.throttleCutoffAxis,-1);close(r.lastThrottle(),1);assert(r.args[155]==0)
    r.send(Keys.ThrottleCutoffHold,1)
    assert(r.args[155]==1 and r.messages[1]=='Throttle idle-stop hold OPEN')
    for cycle=1,3 do
        for _,position in ipairs({0,idle/2,idle,1,idle,0})do
            r.send(Keys.throttleCutoffAxis,1-2*position)
            close(r.lastThrottle(),position<idle and position/idle-1 or (position-idle)/(1-idle))
            assert(r.args[155]==1,'Hold must keep the stop open across idle crossings')
        end
    end
    local prior=r.args[154];r.send(Keys.ThrottleCutoffHold,0)
    assert(r.messages[2]=='Throttle idle-stop hold RELEASED')
    close(r.args[154],prior);assert(r.args[155]==1,'Release below idle must not lift the lever or close through it')
    r.send(Keys.throttleCutoffAxis,1-2*idle);close(r.lastThrottle(),0);assert(r.args[155]==0)
    r.send(Keys.throttleCutoffAxis,1);close(r.lastThrottle(),0)
    r.send(Keys.ThrottleCutoff,1);close(r.lastThrottle(),-1) -- original behavior restored
end
end

-- Stationary closed axis intentionally responds to hold press. Release above/at
-- idle locks without a jump; malformed and duplicate events produce no packets.
h=scenario('GROUND_HOT',37.5)
h.send(Keys.throttleCutoffAxis,1);close(h.lastThrottle(),0)
h.send(Keys.ThrottleCutoffHold,1);close(h.lastThrottle(),-1)
count=#h.packets
for _,value in ipairs({1,1,-1,.5,0/0,math.huge,-math.huge,'1'})do h.send(Keys.ThrottleCutoffHold,value)end
assert(#h.packets==count and #h.messages==1 and h.args[155]==1)
h.send(Keys.throttleCutoffAxis,-1);close(h.lastThrottle(),1);assert(h.args[155]==1)
h.send(Keys.ThrottleCutoff,1);assert(h.args[155]==1,'End cannot close a held-open stop')
h.helper:performClickableAction(device_commands.throttleIdleCutoff,0);assert(h.args[155]==1)
h.send(Keys.ThrottleCutoffHold,0);close(h.lastThrottle(),1);assert(h.args[155]==0 and #h.messages==2)
count=#h.packets;h.send(Keys.ThrottleCutoffHold,0)
assert(#h.packets==count and #h.messages==2)
h.send(Keys.throttleCutoffAxis,1);close(h.lastThrottle(),0)
-- Exact idle is lockable on release, including a hold that began with no axis.
h=scenario('GROUND_HOT',37.5);h.send(Keys.ThrottleCutoffHold,1)
h.send(Keys.throttleCutoffAxis,.25);close(h.lastThrottle(),0);assert(h.args[155]==1)
h.send(Keys.ThrottleCutoffHold,0);close(h.lastThrottle(),0);assert(h.args[155]==0)
h.send(Keys.throttleCutoffAxis,1);close(h.lastThrottle(),0)

-- Manual input cancels cached hardware ownership while held. Button release
-- must not replay a stale cutoff sample over mouse/keyboard/legacy-axis input.
for _,mode in ipairs({'mouse','keyboard','legacy'})do
    h=scenario('GROUND_HOT',37.5)
    h.send(Keys.throttleCutoffAxis,1);h.send(Keys.ThrottleCutoffHold,1);close(h.lastThrottle(),-1)
    if mode=='mouse'then h.helper:performClickableAction(device_commands.throttle,.5)
    elseif mode=='keyboard'then h.helper:performClickableAction(device_commands.throttle,.5);h.send(Keys.ThrottleIncrease,1)
    else h.send(Keys.throttleAxis,0)end
    local prior=h.args[154];h.send(Keys.ThrottleCutoffHold,0);close(h.args[154],prior);assert(h.args[155]==0)
    h.send(Keys.ThrottleCutoffHold,1);close(h.args[154],prior);assert(h.args[155]==1)
    h.send(Keys.throttleAxis,1);close(h.lastThrottle(),0) -- legacy axis is never rescaled
end

-- Below-idle manual input is not lifted on button release. Initialization clears
-- held state, including cold/hot/air starts, without replaying old hardware input.
for _,birth in ipairs({'GROUND_COLD','GROUND_HOT','AIR_HOT'})do
    h=scenario('GROUND_HOT',37.5);h.send(Keys.ThrottleCutoffHold,1)
    h.helper:performClickableAction(device_commands.throttle,-.5);h.send(Keys.ThrottleCutoffHold,0)
    close(h.args[154],-.5);assert(h.args[155]==1)
    h.helper:performClickableAction(device_commands.throttle,0);assert(h.args[155]==0)
    h.send(Keys.ThrottleCutoffHold,1);assert(h.args[155]==1)
    count=#h.packets;local messageCount=#h.messages
    LockOn_Options.init_conditions.birth_place=birth;post_initialize()
    assert(#h.packets==count and #h.messages==messageCount)
    h.send(Keys.throttleCutoffAxis,-1);assert(h.args[155]==0)
    h.send(Keys.throttleCutoffAxis,1);close(h.lastThrottle(),0)
    h.send(Keys.ThrottleCutoffHold,0);close(h.lastThrottle(),0) -- stale release after reset is inert
    h.send(Keys.ThrottleCutoffHold,1);close(h.lastThrottle(),-1)
    assert(h.messages[#h.messages]=='Throttle idle-stop hold OPEN')
end

-- Both real profiles restore unassigned hold, preserve END, retire bypass toggle
-- with explicit press/release values and keep the two separate axes.
for _,kind in ipairs({'keyboard','joystick'}) do
    folder=root..'Input/'..kind..'/'
    external_profile=function() return {keyCommands={},axisCommands={}} end
    defaultDeviceAssignmentFor=function() return {} end
    join=function(target,values) for _,v in ipairs(values) do target[#target+1]=v end end
    _=function(s) return s end
    local profile=dofile(folder..'default.lua')
    local stops,holds,oldAxes,newAxes=0,0,0,0
    for _,row in ipairs(profile.keyCommands) do
        assert(row.name~='Throttle Idle Stop Bypass - Toggle' and row.down~=Keys.ThrottleCutoffBypass
            and row.up~=Keys.ThrottleCutoffBypass and row.pressed~=Keys.ThrottleCutoffBypass)
        if row.down==Keys.ThrottleCutoff then
            stops=stops+1
            if kind=='keyboard' then assert(row.combos[1].key=='End') end
        end
        if row.down==Keys.ThrottleCutoffHold then
            holds=holds+1
            assert(row.name=='Throttle Idle Stop - Hold' and not row.combos)
            assert(row.up==Keys.ThrottleCutoffHold and row.value_down==1 and row.value_up==0)
            assert(not row.pressed,'Hold uses explicit down/up values, not repeated key commands')
        end
    end
    for _,row in ipairs(profile.axisCommands) do
        if row.name=='Throttle' then assert(row.action==Keys.throttleAxis);oldAxes=oldAxes+1 end
        if row.name=='Throttle including cutoff' then
            assert(row.action==Keys.throttleCutoffAxis and not row.combos);newAxes=newAxes+1
        end
    end
    assert(stops==1 and holds==1)
    if kind=='joystick' then assert(oldAxes==1 and newAxes==1) end
end
print('PASS: unchanged default cutoff/END/mouse behavior, optional hold-to-release with safe release/reset/manual ownership, retired bypass ignored, preserved IDs/detents and profiles (not native acceptance)')
