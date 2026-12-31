-- Exercise the actual analog gauge definition and modern flight page publisher.
LockOn_Options={script_path=(AH6L_TEST_ROOT or './')..'Cockpit/Scripts/'}
function LoRegisterPanelControls() return {} end
function CreateGauge(kind) return {kind=kind} end
dofile(LockOn_Options.script_path..'mainpanel_init.lua')
assert(IASneedle.kind=='parameter' and IASneedle.parameter_name=='EFM_IAS_MPS')
assert(IASneedle.arg_number==300 and IASneedle.input[4]==20.578 and IASneedle.output[4]==.3011)

local p={AH6L_AVIONICS_KIT=1,DC_Bus_Voltage=28,FM_PHYSICS_REVISION=25,EFM_IAS_MPS=0}
function get_param_handle(name)
    return {get=function()return p[name]end,set=function(_,v)p[name]=v end}
end
function get_base_data()
    return {getIndicatedAirSpeed=function()return 30 end,getSelfVelocity=function()return 0,0,30 end}
end
function make_default_activity()end
dofile(LockOn_Options.script_path..'TGP/flight_device.lua')
update()
assert(p.AH6LFLT_IAS_VALID==1 and p.AH6LFLT_IAS_NUM==0 and p.AH6LFLT_GS=='GS 58 KT')
p.EFM_IAS_MPS=40*1852/3600
update()
assert(p.AH6LFLT_IAS=='40 KT' and math.abs(p.AH6LFLT_IAS_NUM-40)<.001)
p.FM_PHYSICS_REVISION=0
update()
assert(p.AH6LFLT_IAS_VALID==0)
