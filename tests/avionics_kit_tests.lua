-- Exercise the aircraft declarations, cockpit contexts and simulated inventory.
-- DCS menu filtering, store replication and native picking require a live test.
local root=AH6L_TEST_ROOT or './'
local scripts=root..'Cockpit/Scripts/'
local props,stores,declared={},{},{}
local function noop()end
local function identity(value)return value end
local function context(path)
    local env=setmetatable({LockOn_Options={script_path=path,init_conditions={birth_place='GROUND_HOT'}},
        get_aircraft_type=function()return 'AH-6L'end,
        get_aircraft_property_or_nil=function(k)return props[k]end,
        GetDevice=function(id)
            assert(id==2)
            return {get_station_info=function(_,i)return stores[i]end}
        end,
        get_param_handle=function()return {get=function()return 28 end}end,
        CreateGauge=function()error('Child installation must have only one argument writer')end,
        lfs={writedir=function()return ''end}}, {__index=_G})
    env.dofile=function(file)return setfenv(assert(loadfile(file)),env)()end
    return env
end
local db=context(root)
db.current_mod_path=root:sub(1,-2)
db._=identity;db.aircraft_task=identity;db.verbose_to_dmg_properties=identity
db.pylon=function(n,_,x,y,z,options,items)return {number=n,label=options.DisplayName,items=items}end
db.add_aircraft=function(a)db.aircraft=a end
db.declare_loadout=function(store)declared[store.CLSID]=store end
db.declare_plugin=noop;db.mount_vfs_liveries_path=noop
db.mount_vfs_model_path=noop;db.mount_vfs_texture_path=noop
db.make_view_settings=noop;db.make_flyable=noop;db.add_plugin_systems=noop;db.plugin_done=noop
db.EFM={};db.CAT_PODS=77;db.WSTYPE_PLACEHOLDER=88
db.WOLALIGHT_STROBES=1;db.WOLALIGHT_LANDING_LIGHTS=2;db.WOLALIGHT_NAVLIGHTS=3
db.WOLALIGHT_FORMATION_LIGHTS=4;db.WOLALIGHT_IR_FORMATION=5
local load=db.dofile
db.dofile=function(file)
    if file:match('/Weapons/SmokeRockets.lua$')then return load(file)end
    if file:find('/Weapons/')or file:find('/UnitPayloads/')or file:match('/Views.lua$')or file:match('/FM_Config.lua$')then return end
    return load(file)
end
local checkMarkers=load(root..'tests/smoke_rocket_tests.lua')(db)
load(root..'entry.lua')
local stations=db.aircraft.Pylons
checkMarkers(stations,declared,load(scripts..'Systems/StoresDisplay.lua'))
assert(#stations==8 and stations[7].label=='TGP'and stations[8].label=='Avionics')
for i,p in ipairs(stations)do assert(p.number==i)end
local controls={}
for _,p in ipairs(db.aircraft.AddPropAircraft)do controls[p.id]=p end
local solo=assert(controls.SoloFlight)
assert(solo.control=='checkbox' and solo.defValue==false and solo.weightWhenOn==-80)
assert(solo.arg==1006 and controls.DoorsOn.arg==1003 and controls.IRexhaustOn.arg==1004)
for _,p in ipairs(db.aircraft.AddPropAircraft)do
    assert(p==solo or p.arg~=solo.arg)
end
assert(db.aircraft.crew_size==2 and db.aircraft.crew_members[2].can_be_playable)
assert(not controls.MFDsInstalled)
for index,key in pairs({[7]='AllowTGPInstallation',[8]='AllowMFDInstallation'})do
    local control=controls[key]
    assert(control.control=='comboList'and control.defValue==1)
    assert(control.values[2].id==control.defValue and control.values[2].dispName=='Yes')
    assert(control.forcedPylons[0][index]=='<CLEAN>'and not control.forcedPylons[1])
    local items=stations[index].items
    assert(items[1].CLSID=='<CLEAN>'and #items==2)
    local store=assert(declared[items[2].CLSID])
    assert(store.category==db.CAT_PODS and store.Count==1)
    assert(not store.gun_mounts and not store.launchers)
    stores[index-1]={CLSID=store.CLSID,count=1}
end
assert(stores[6].CLSID=='{AH6L_MX15D_CHIN}'and stores[7].CLSID=='{AH6L_MFD_MFK_KIT}')
local device=context(scripts)
device.dofile(scripts..'TGP/device.lua')
-- Missions without either permission can start empty and fit either item later.
for _,legacy in ipairs({'unset','unchecked'})do
    if legacy=='unchecked'then props.MFDsInstalled=false end
    stores[6].count=0;stores[7].count=0
    assert(not device.AH6LMFD_INSTALLED()and not device.AH6LTGP_INSTALLED())
    assert(device.dofile(scripts..'Modern/installation.lua').enabled())
    stores[6].count=1;stores[7].count=1
    assert(device.AH6LMFD_INSTALLED()and device.AH6LTGP_INSTALLED())
end
props.MFDsInstalled=true
for a=0,1 do
    props.AllowMFDInstallation=a
    for t=0,1 do
        props.AllowTGPInstallation=t
        for m=0,1 do
            for p=0,1 do
                stores[7].count=m;stores[6].count=p
                assert(device.AH6LMFD_INSTALLED()==(a*m==1))
                assert(device.AH6LMFD_FOLD_AVAILABLE()==(a*m==1))
                assert(device.AH6LMFD_DC_AVAILABLE()==(a*m==1))
                assert(device.AH6LTGP_INSTALLED()==(t*p==1))
            end
        end
    end
    -- Child creation depends only on permission, even with an empty station.
    stores[7].count=0
    local registration=context(scripts)
    registration.creators={};registration.indicators={}
    registration.dofile(scripts..'TGP/register.lua')
    assert(registration.creators[20] and #registration.indicators==a*3)
    assert((registration.creators[23]~=nil)==(a==1))
    for _,folder in ipairs({'MFD10','MFD10Copilot','MFK'})do
        local path=root..'Cockpit/'..folder..'/'
        local child=context(path)
        child.dofile(path..'device_init.lua')
        child.dofile(path..'mainpanel_init.lua')
        assert((child.creators[1]~=nil)==(a==1)and (child.shape_name~=nil)==(a==1))
        if a==0 then
            assert(next(child.creators)==nil)
        elseif folder=='MFK'then
            assert(child.creators[1][1]=='avLuaDevice'and child.creators[1][2]==path..'device.lua')
            assert(child.creators[2][1]=='AH6LMFKMount')
        else
            assert(child.creators[1][1]=='AH6LMFDButtonBridge')
        end
    end
end
local reports={}
device.AH6LMFD_MOUNT_STATUS(0,-1,-1,-1) -- no logger in this host
device.log={INFO=3,write=function(tag,level,text)
    assert(tag=='AH6L_AVIONICS'and level==3)
    reports[#reports+1]=text
end}
device.AH6LMFD_MOUNT_STATUS(1,1,0,-1)
device.AH6LMFD_MOUNT_STATUS(1,1,1,1)
device.AH6LMFD_MOUNT_STATUS(0,0,0,0)
assert(reports[1]=='kit=1 arg928 writes: pilot=1 copilot=0 mfk=-1')
assert(reports[2]=='kit=1 arg928 writes: pilot=1 copilot=1 mfk=1')
assert(reports[3]=='kit=0 arg928 writes: pilot=0 copilot=0 mfk=0')
for i=1,100 do device.AH6LMFD_MOUNT_STATUS(i%2,0,0,0)end
assert(#reports==64)
for _,bad in ipairs({-1,0,0/0,math.huge,'1',false})do
    stores[7].count=bad;assert(not device.AH6LMFD_INSTALLED())
end
stores[7]=stores[6];assert(not device.AH6LMFD_INSTALLED())
stores[7]=nil;assert(not device.AH6LMFD_INSTALLED())
device.GetDevice=function()error('not initialized')end
assert(not device.AH6LMFD_INSTALLED()and not device.AH6LTGP_INSTALLED())
props.AllowMFDInstallation=nil
assert(device.AH6LMFD_INSTALLED()) -- old checkbox, no new permission
props.MFDsInstalled=false;assert(not device.AH6LMFD_INSTALLED())
local hidden,updates={},0
device.get_clickable_element_reference=function(name)
    return {hide=function(_,v)hidden[name]=v end,update=function()updates=updates+1 end}
end
local picking=device.dofile(scripts..'Modern/installation.lua').picking({'key','hinge'})
picking(false);picking(false);assert(hidden.key and hidden.hinge and updates==2)
picking(true);assert(not hidden.key and not hidden.hinge and updates==4)
picking(false);assert(hidden.key and hidden.hinge and updates==6)
print('PASS: avionics declarations, permissions, inventory transitions and child panel gates')
