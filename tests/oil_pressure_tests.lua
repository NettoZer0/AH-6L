-- Actual shared MFD systems logic, no DCS runtime or personal files.
local root=AH6L_TEST_ROOT or'./'
local params={FM_PHYSICS_REVISION=14,EFM_NR_RPM=100,MainFuelTank_lb=200,AftFuelTank_lb=0,
    ENG_OIL_SCHEMA=1,ENG_OIL_VALID=1,ENG_OIL_PRESSURE_PSI=40,ENG_OIL_QUALIFIED=1,ENG_OIL_LOW=1,
    ENG_OIL_THERMAL_VALID=1,ENG_OIL_TEMPERATURE_C=-20,
    XMSN_OIL_SCHEMA=1,XMSN_OIL_VALID=1,XMSN_OIL_PRESSURE_PSI=40,XMSN_OIL_TEMPERATURE_C=65,
    TAIL_OIL_TEMPERATURE_C=50,XMSN_OIL_LOW=0,XMSN_OIL_HOT=0,
    ELEC_SCHEMA=1,ELEC_VALID=1,ELEC_GENERATOR_ONLINE=1}
local drawCalls={}
local scratch=dofile(root..'Cockpit/Scripts/Modern/scratchpad.lua').new()
local sys=dofile(root..'Cockpit/Scripts/Modern/systems.lua').new({scratch=scratch,
    get=function(k)return params[k]or 0 end,set=function(k,v)params[k]=v end,
    draw=function(arg)drawCalls[arg]=true;return 0 end})
local now=0
local function tick()now=now+.1;sys:update(now)end
for _,page in ipairs({'MAIN','SYSTEMS','ENG','FUEL','WPN','LSR','SETTINGS','ELEC','XMSN'})do
    sys:visible(1,page,true);sys:visible(2,page,true);tick()
    assert(params.AH6LSYS_ALERT=='ENG OIL PRESS'and params.AH6LSYS_ALERT_COUNT==1)
    params.ENG_OIL_LOW=0;params.XMSN_OIL_LOW=1;tick()
    assert(params.AH6LSYS_ALERT=='XMSN OIL PRESS'and params.AH6LSYS_ALERT_COUNT==1)
    params.XMSN_OIL_LOW=0;params.ENG_OIL_LOW=1
end
assert(params.AH6LSYS_OIL_PRESS=='OIL 40.0 PSI'and not drawCalls[319])
assert(params.AH6LSYS_OIL_TEMP=='OIL -20.0 C'and not drawCalls[318])
assert(params.AH6LSYS_XMSN_PRESS=='XMSN 40.0 PSI'and params.AH6LSYS_XMSN_TEMP=='XMSN 65.0 C')
assert(params.AH6LSYS_TAIL_TEMP=='TAIL 50.0 C')
params.ENG_OIL_LOW=0;tick();assert(params.AH6LSYS_ALERT=='')
params.ENG_OIL_QUALIFIED=0;params.ENG_OIL_PRESSURE_PSI=0;tick();assert(params.AH6LSYS_ALERT=='')
params.ENG_OIL_TEMPERATURE_C=145;tick();assert(params.AH6LSYS_OIL_TEMP=='OIL 145.0 C')
params.ENG_OIL_THERMAL_VALID=0;tick();assert(params.AH6LSYS_ALERT=='OIL DATA'and params.AH6LSYS_OIL_TEMP=='---')
params.ENG_OIL_THERMAL_VALID=1
params.XMSN_OIL_LOW=1;tick();assert(params.AH6LSYS_ALERT=='XMSN OIL PRESS')
params.XMSN_OIL_LOW=0;params.XMSN_OIL_HOT=1;tick();assert(params.AH6LSYS_ALERT=='XMSN OIL TEMP')
for _,key in ipairs({'XMSN_OIL_SCHEMA','XMSN_OIL_VALID','XMSN_OIL_PRESSURE_PSI','XMSN_OIL_TEMPERATURE_C','TAIL_OIL_TEMPERATURE_C','XMSN_OIL_LOW','XMSN_OIL_HOT'})do
    local old=params[key];params[key]=0/0;tick()
    assert(params.AH6LSYS_ALERT=='XMSN OIL DATA'and params.AH6LSYS_XMSN_PRESS=='---'and params.AH6LSYS_TAIL_TEMP=='---')
    params[key]=old
end
params.XMSN_OIL_HOT=0
params.ENG_OIL_VALID=0;tick();assert(params.AH6LSYS_ALERT=='OIL DATA'and params.AH6LSYS_OIL_PRESS=='---')
params.ENG_OIL_VALID=1;params.ENG_OIL_LOW=1;tick();assert(params.AH6LSYS_ALERT=='OIL DATA')
params.ENG_OIL_QUALIFIED=1;params.ENG_OUT_WARN=1;params.EFM_NR_RPM=80
params.XMSN_OIL_LOW=1;params.XMSN_OIL_HOT=1
local seen={}
for i=1,50 do tick();seen[params.AH6LSYS_ALERT]=true end
assert(seen['ENGINE OUT']and seen['LOW ROTOR RPM']and seen['ENG OIL PRESS'])
assert(seen['XMSN OIL PRESS']and seen['XMSN OIL TEMP'])
params.ENG_OIL_PRESSURE_PSI=0/0;tick();assert(params.AH6LSYS_OIL_PRESS=='---')
params.FM_PHYSICS_REVISION=0;tick();assert(params.AH6LSYS_ALERT=='ENG DATA')
print('PASS: independent engine/transmission oil cautions on all pages, raw temperature/PSI, invalid data and fair cycling')
