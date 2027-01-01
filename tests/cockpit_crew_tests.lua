-- Run the real profiles and EFM helper with mocked DCS command delivery.
local root = AH6L_TEST_ROOT or './'
LockOn_Options = {script_path=root..'Cockpit/Scripts/',init_conditions={}}
function external_profile() return {keyCommands={},axisCommands={}} end
function defaultDeviceAssignmentFor() return {} end
function join(to,from) for _,v in ipairs(from) do to[#to+1]=v end end
function _(s) return s end

local actions = {}
for _,kind in ipairs({'keyboard','joystick'}) do
    folder = root..'Input/'..kind..'/'
    local profile = dofile(folder..'default.lua')
    assert(Keys.ToggleCockpitCrew==10031)
    local action
    for _,row in ipairs(profile.keyCommands) do
        if row.down==Keys.ToggleCockpitCrew then
            assert(not action and row.name=='Show/Hide Pilot Bodies in Cockpit')
            assert(row.category=='General' and row.value_down==1 and not row.pressed and not row.up)
            action = row
        end
        for _,combo in ipairs(row.combos or {}) do
            if combo.key=='P' and combo.reformers and #combo.reformers==1 and combo.reformers[1]=='RShift' then
                assert(row.down==Keys.ToggleCockpitCrew)
            end
        end
    end
    assert(action)
    if kind=='keyboard' then
        local key = action.combos[1]
        assert(key.key=='P' and #key.reformers==1 and key.reformers[1]=='RShift')
    else
        assert(not action.combos)
    end
    actions[#actions+1] = action
end

local listeners,writes = {},{}
local seat
local function noop() end
local function zero() return 0 end
local helper = {listen_command=function(_,id) listeners[id]=true end,
                performClickableAction=noop,listen_event=noop}
function GetSelf() return helper end
function get_param_handle() return {get=zero,set=noop} end
make_default_activity=noop
get_plugin_option_value=zero
get_cockpit_draw_argument_value=zero
function get_clickable_element_reference() return {update=noop} end
function get_player_crew_index()
    if seat=="unavailable" then error("Changing seats") end
    return seat
end
function set_aircraft_draw_argument_value(id,value)
    if id==288 or id==289 then writes[#writes+1]={id,value}
    else assert(id==510 or id==511,'Unexpected exterior write: '..id) end
end
function dispatch_action() error('Unexpected FM input') end
dofile(LockOn_Options.script_path..'Systems/EFM_Helper.lua')
local full,body,hidden = 0,.375,.75
local function check(pilot,copilot)
    assert(#writes==2 and writes[1][1]==288 and writes[2][1]==289)
    assert(writes[1][2]==pilot and writes[2][2]==copilot)
    writes={}
    update()
    assert(#writes==0,'Unchanged seat should not rewrite the model')
end
for _,birth in ipairs({'GROUND_COLD','GROUND_HOT','AIR_HOT'}) do
    LockOn_Options.init_conditions.birth_place=birth
    for i,row in ipairs(actions) do
        assert(listeners[row.down])
        local function press()
            SetCommand(row.down,row.value_down)
            SetCommand(row.down,0)
        end
        seat=i-1
        post_initialize()
        check(hidden,hidden)
        press()
        for _,own in ipairs({body,hidden}) do
            check(seat==0 and own or full,seat==1 and own or full)
            local previous=seat
            for _,invalid in ipairs({-1,2,"unavailable"}) do
                seat=invalid
                update()
                check(own,own)
                seat=previous
                update()
                check(seat==0 and own or full,seat==1 and own or full)
            end
            seat=1-previous
            update()
            check(seat==0 and own or full,seat==1 and own or full)
            press()
        end
        check(hidden,hidden)
        seat=nil
        press()
        check(body,body)
        seat=0
        update()
        check(body,full)
    end
end
