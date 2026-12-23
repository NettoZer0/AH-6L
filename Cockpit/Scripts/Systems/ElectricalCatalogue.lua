-- SPDX-License-Identifier: GPL-3.0-only
-- Aircraft integration groups, not a reproduction of an aircraft breaker panel.
-- Order is checked against ElectricalLoads.h. No unverified 3D argument mapping.
local names={
    'PUMP','GOVERNOR','ATTITUDE','HEADING','ARGUS','GPS','TACAN','ARC186','ARC182',
    'ARC210','INTERCOM','RADALT','RWR','VIDS','FQI','CLOCK','CAUTION','LANDING',
    'POSITION','RADIO_LIGHTS','PANEL_LIGHTS','AMS_LIGHTS','WEAPONS','LEFT_GUN','RIGHT_GUN',
    'MFD_PILOT','MFD_COPILOT','KEYPAD','SENSOR','PITOT','STARTER','GENERATOR','INVERTER',
    'STROBE','AUTO_REIGN' -- Append only: keep all existing breaker input IDs.
}
local M={names=names}
function M.profile(_,device)
    local rows={}
    for i,name in ipairs(names)do
        local label=name:gsub('_',' ')
        rows[#rows+1]={down=3400+i,up=3400+i,value_down=1,value_up=0,cockpit_device_id=device,
            name=_('Breaker '..label..' - Toggle OPEN/CLOSED'),category=_('Electrical breakers')}
        rows[#rows+1]={down=3500+i,value_down=1,cockpit_device_id=device,
            name=_('Breaker '..label..' - Pull OPEN'),category=_('Electrical breakers')}
        rows[#rows+1]={down=3500+i,value_down=0,cockpit_device_id=device,
            name=_('Breaker '..label..' - Push CLOSED'),category=_('Electrical breakers')}
    end
    return rows
end
return M
