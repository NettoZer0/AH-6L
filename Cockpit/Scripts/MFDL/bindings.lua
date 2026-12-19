-- Keyboard/HOTAS entry to the same schema/control path used by the child bridge.
-- Root NAV owns these listeners; device 1 would address the aircraft helper,
-- NOT either MFD's child context. No default keys or direct service calls.
local M={}
local knobs={
    MODE='MODE (OFF / NT / DAY)',SYM='SYM BRT (screen brightness)',
    BRT='BRT (TGP camera brightness)',CONT='CONT (TGP camera contrast)',
    PNL='PNL (bezel lighting)',
}
function M.hint(key)
    if knobs[key]then return 'MFD-L '..knobs[key]..' - Left increase / right decrease'end
    return 'MFD-L '..key..' - See current on-screen label'
end
function M.profile(translate,layout)
    local rows={}
    for side,name in ipairs({'Pilot','Copilot'})do
        for i,control in ipairs(layout.controls)do
            local directions=control.kind=='button'and{1}or{1,-1}
            for _,direction in ipairs(directions)do
                local suffix=control.kind=='button'and''or(direction==1 and' - Increase'or' - Decrease')
                local command=layout.raw_bases[side]+i
                if direction==-1 then command=3913+(side-1)*5+i-17 end
                rows[#rows+1]={down=command,up=command,cockpit_device_id=23,
                    value_down=1,value_up=0,
                    name=translate(name..' MFD - '..control.key..suffix),
                    category=translate(name..' MFD Bezel')}
            end
        end
    end
    return rows
end
return M
