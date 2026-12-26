-- SPDX-License-Identifier: GPL-3.0-only
-- AI radio menus only, never microphone/VOIP/SRS PTT. Keyboard defaults are opt-in.
return {profile=function(translate,device,keyboardDefaults)
    local out={}
    for _,item in ipairs({{4802,'ATC/AI Radio Menu - Selected ICS Radio'},
        {4803,'ATC/AI Radio Menu - ARC-186 (VHF)'},{4804,'ATC/AI Radio Menu - ARC-182 (UHF)'},
        {4805,'ATC/AI Radio Menu - ARC-210 (V/UHF)'}})do
        local row={down=item[1],value_down=1,cockpit_device_id=device or 19,
            name=translate(item[2]),category=translate('Communications')}
        if keyboardDefaults==true and item[1]==4802 then
            row.combos={{key='\\',reformers={'RAlt'}}}
        end
        out[#out+1]=row
    end
    return out
end}
