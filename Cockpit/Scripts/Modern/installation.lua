-- Permission is fixed at spawn. Only the root cockpit reads the live station.
local M={CLSID='{AH6L_MFD_MFK_KIT}',station=7} -- DCS station 8, zero based
local function property(key)
    local getter=get_aircraft_property_or_nil or get_aircraft_property
    if type(getter)~='function'then return false end
    local ok,value=pcall(getter,key)
    if ok then return value end
    return false
end
local function yes(value)return value==true or value==1 end
local function policy()
    local allowed=property('AllowMFDInstallation')
    -- Older missions permit rearming. Only a checked legacy box implies a fit.
    if allowed==nil then return true,yes(property('MFDsInstalled')) end
    return yes(allowed),false
end
function M.enabled()
    local allowed=policy()
    return allowed
end
function M.tgpAllowed()
    local allowed=property('AllowTGPInstallation')
    return allowed==nil or yes(allowed) -- legacy missions allowed station 7
end
function M.sample(getDevice)
    local allowed,legacy=policy()
    if not allowed or legacy then return allowed end
    local ok,info=pcall(function()return getDevice(2):get_station_info(M.station)end)
    return ok and type(info)=='table'and info.CLSID==M.CLSID and
        type(info.count)=='number'and info.count>0 and info.count<math.huge
end

-- Refresh cached picking volumes when the model's visibility changes.
function M.picking(names)
    local last
    return function(installed)
        if installed==last then return end
        last=installed
        if type(get_clickable_element_reference)~='function'then return end
        for _,name in ipairs(names)do
            local ok,ref=pcall(get_clickable_element_reference,name)
            if ok and ref then
                pcall(function()ref:hide(not installed)end)
                pcall(function()ref:update()end)
            end
        end
    end
end
return M
