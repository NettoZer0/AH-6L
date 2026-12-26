-- No aircraft systems or accepted flight-model parameters are modified.
local exterior=LockOn_Options.script_path..'../../TGPExteriorRuntimeAssets/'
AH6LCAMERA_MOUNT=dofile(exterior..'geometry.lua').cameraMount(dofile(exterior..'placement.lua'))
AH6LTGP_LOG_DIR=lfs.writedir()..'Logs/'
-- Explicit opt-in for native TGP diagnostics. No deliberately invalid log paths.
-- Effective with a matching native bundle; older DLLs ignore this flag.
AH6LTGP_DIAGNOSTICS=false
local range=dofile(LockOn_Options.script_path..'TGP/terrain_range.lua')
local cast_range=range.new_tick_cache()
local ok,terrain=pcall(require,'terrain')
local heading=dofile(LockOn_Options.script_path..'TGP/heading.lua')
local sensors
function AH6LCOMPASS_SAMPLE(x,z,fx,fz)
    -- Retry if unavailable during initialization; never use stale heading values.
    if not sensors and type(get_base_data)=='function'then
        local available,data=pcall(get_base_data);if available then sensors=data end
    end
    return heading.solve(sensors,x,z,fx,fz)
end
function AH6LTERRAIN_RANGE(x,y,z,dx,dy,dz)
    if not ok or type(terrain.GetHeight)~='function' then return -1 end
    local stamp=type(get_model_time)=='function' and get_model_time() or nil
    return cast_range(stamp,terrain.GetHeight,x,y,z,dx,dy,dz,20000)
end

local inventory=dofile(LockOn_Options.script_path..'TGP/loadout.lua')
local modern=dofile(LockOn_Options.script_path..'Modern/installation.lua')
function AH6LTGP_INSTALLED() return modern.tgpAllowed() and inventory.sample(GetDevice) end
function AH6LMFD_INSTALLED() return modern.sample(GetDevice) end

-- Transition samples only. A child may update one tick after the request.
-- -1 means no model write; the reported commands cannot confirm rendering.
local mountReports=0
function AH6LMFD_MOUNT_STATUS(fitted,pilot,copilot,keypad)
    if mountReports>=64 or type(log)~='table'or type(log.write)~='function'then return end
    mountReports=mountReports+1
    log.write('AH6L_AVIONICS',log.INFO,string.format(
        'kit=%d arg928 writes: pilot=%d copilot=%d mfk=%d',fitted,pilot,copilot,keypad))
end

-- Read-only authoritative supply gate. Battery, generator and external power
-- are already resolved by the EFM into this bus; never operate their switches.
local mfd_dc
-- Initial switch and hinge positions are independent of the first bus sample.
-- Leave the component defaults intact if no start condition was supplied.
local birth=LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
AH6LMFD_HOT_START=nil
if modern.enabled()then
    if birth=='GROUND_COLD'then AH6LMFD_HOT_START=false
    elseif birth=='GROUND_HOT'or birth=='AIR_HOT'then AH6LMFD_HOT_START=true end
end
function AH6LMFD_FOLD_AVAILABLE()return AH6LMFD_INSTALLED()end
function AH6LMFD_DC_AVAILABLE()
    if not AH6LMFD_INSTALLED()then return false end
    local ok,value=pcall(function()
        if not mfd_dc then mfd_dc=get_param_handle('DC_Bus_Voltage')end
        return mfd_dc:get()
    end)
    return ok and type(value)=='number'and value==value and value<math.huge and value>18
end

-- Independent supply gates; installation remains a physical loadout fact.
local equipmentFeed=dofile(LockOn_Options.script_path..'Systems/ElectricalPower.lua')
local equipmentSupplies={MFD_PILOT=equipmentFeed('MFD_PILOT'),
    MFD_COPILOT=equipmentFeed('MFD_COPILOT'),SENSOR=equipmentFeed('SENSOR')}
function AH6L_EQUIPMENT_POWER_AVAILABLE(name)
    local feed=equipmentSupplies[name]
    return feed~=nil and feed:get()>18
end

-- Called ONLY by the native sensor's simulation update, never its render thread.
local slaveHandles={}
function AH6LNAV_SLAVE_REQUEST()
    local function read(key)
        if not slaveHandles[key]then slaveHandles[key]=get_param_handle('AH6LNAV_SLAVE_'..key)end
        return slaveHandles[key]:get()
    end
    local seq=read('SEQ');local stamp=read('TIME')
    local x,y,z=read('X'),read('Y'),read('Z');local protocol=read('PROTOCOL')
    if read('SEQ')~=seq then return 0,0,0,0,0,0 end
    return seq,stamp,x,y,z,protocol
end

dofile(LockOn_Options.script_path..'MFDL/clipboard_device.lua')
