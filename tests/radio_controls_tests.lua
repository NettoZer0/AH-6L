-- Exercise aircraft radio state and clickables with stock API calls stubbed.
local scripts=(AH6L_TEST_ROOT or './')..'Cockpit/Scripts/'
local parameters={Radio_Bus_Voltage=28}
local args={}
local function radio(name)
    local e=setmetatable({},{__index=_G})
    e.LockOn_Options={script_path=scripts,common_script_path='common/',init_conditions={birth_place='GROUND_HOT'}}
    e.dofile=function(p)
        if p:sub(1,7)~='common/' then return setfenv(assert(loadfile(p)),e)() end
    end
    e.require=function(p)assert(p=='i_18n');return{translate=function(s)return s end}end
    e.make_default_activity=function()end
    e.get_aircraft_mission_data=function()return {{channels={121.5}},{channels={251}},{channels={305}}}end
    e.get_param_handle=function(k)return{get=function()return parameters[k]or 0 end,
        set=function(_,v)parameters[k]=v end}end
    local dev={listen_command=function()end}
    function dev:performClickableAction(cmd,v)e.SetCommand(cmd,v)end
    function dev:set_frequency(v)self.hz=v end
    function dev:get_frequency()return self.hz end
    function dev:set_volume(v)self.vol=v end
    function dev:set_squelch(v)self.sq=v end
    function dev:set_on(v)self.on=v end
    function dev:set_modulation(v)self.mod=v end
    e.GetSelf=function()return dev end
    e.GetDevice=function(id)assert(id==0);return{set_argument_value=function(_,a,v)args[a]=v end}end
    e.dofile(scripts..'Radios/'..name..'.lua')
    e.post_initialize();e.update()
    local function cmd(key,v)
        e.SetCommand(assert(e.device_commands[name..'_'..key]),v);e.update()
    end
    return e,dev,cmd
end

local a,one,first=radio('ARC186')
assert(one.on and one.hz==133e6 and parameters.ARC186_TX_READY==1)
first('mode',1)
assert(one.sq and parameters.ARC186_DF_NOISE==1/6 and parameters.ARC186_TX_READY==0)
first('SquelchToneSw',-1);assert(not one.sq and parameters.ARC186_DF_NOISE==1)
first('vol',.5);assert(parameters.ARC186_DF_NOISE==.125)
first('SquelchToneSw',1);assert(one.sq and parameters.ARC186_DF_NOISE==.125/6)
first('10MHz',6/13);assert(not one.on and parameters.ARC186_DF_NOISE==0)
first('10MHz',8/13);first('1MHz',.1);first('tenthMHz',.5)
assert(one.on and one.hz==111.5e6 and parameters.ARC186_RECEIVE_ONLY==1)
first('mode',.5);assert(parameters.ARC186_DF_NOISE==0 and parameters.ARC186_TX_READY==0)

local _,two,second=radio('ARC182')
second('mode',.75);assert(two.sq and parameters.ARC182_DF_NOISE==1/6)
second('squelch',0);assert(not two.sq and parameters.ARC182_DF_NOISE==1)
parameters.ELEC_CB_ARC182_OPEN=1;second('vol',1)
assert(not two.on and parameters.ARC182_DF_NOISE==0)
parameters.ELEC_CB_ARC182_OPEN=0;second('mode',.5)
assert(two.on and parameters.ARC182_DF_NOISE==0)

local e,three,third=radio('ARC210')
e.class_type={TUMB=1,LEV=2,BTN=3}
e.dofile(scripts..'clickabledata.lua')
local knob=e.elements.PNT_111
assert(knob.arg[1]==911 and knob.arg[2]==111 and knob.relative[2])
assert(knob.action[1]==e.device_commands.ARC210_tunePush and knob.action[2]==e.device_commands.ARC210_tune)
assert(e.elements.PNT_90.arg_value[2]==.5 and e.elements.PNT_88.use_release_message[1])
third('tune',-.05);assert(args[111]==.95 and three.hz==304975000)
third('tune',.05);assert(args[111]==0 and three.hz==305e6)
third('tunePush',1);third('tunePush',0);assert(parameters.ARC210_LINE2:find('DIGIT 1'))
third('cursor',1);third('cursor',0);third('tune',.05);assert(three.hz==315e6)
third('function',5/6);assert(parameters.ARC210_DF_NOISE==1/6)
third('volume',0);assert(parameters.ARC210_DF_NOISE==0)
third('volume',1);parameters.Radio_Bus_Voltage=0;e.update()
assert(not three.on and parameters.ARC210_DF_NOISE==0)

local catalog=a.dofile(scripts..'CockpitBindings.lua')
local actions={}
for _,row in ipairs(catalog.actions())do assert(not actions[row.id]);actions[row.id]=row end
for index,command in ipairs({'TACAN_AA_AG','TACAN_XY'}) do
    local id=11000+(112+index)*16
    local element=e.elements['PNT_'..(118+index)]
    assert(element.action[1]==e.device_commands[command] and element.arg[1]==118+index)
    assert(actions[id].control.command==command and actions[id].operation=='toggle')
    assert(actions[id+1].value==0 and actions[id+2].value==1 and actions[id+3].release==0)
end
local power=11000+53*16
assert(actions[power+1].value==0 and actions[power+2].value==.5 and actions[power+4].value==1)
assert(actions[11000+101*16].value<0 and actions[11000+101*16+1].value>0)
