-- Keyboard/HOTAS entry to the same schema/control path used by the child bridge.
-- Root NAV owns these listeners; device 1 would address the aircraft helper,
-- NOT either MFD's child context. No default keys or direct service calls.
local M={}
local knobs={
    MODE='MODE (OFF / NT / DAY)',SYM='SYM BRT (symbol brightness)',
    BRT='BRT (display / TGP camera brightness)',CONT='CONT (display / TGP camera contrast)',
    PNL='PNL (bezel lighting)',
}
-- BRT must also reach the camera's 10% minimum on the TGP page.
local axisMin={SYM=.15,BRT=.1}
function M.hint(key)
    if axisMin[key]then return 'MFD-L '..knobs[key]..' - Scroll or drag'end
    if knobs[key]then return 'MFD-L '..knobs[key]..' - Left increase / right decrease'end
    return 'MFD-L '..key..' - See current on-screen label'
end
function M.clickable(row,command)
    if axisMin[row.key]then
        -- Absolute wheel/drag axis like ARGUS. Keep the child model's picking
        -- box and follow changes made through DISPLAY or the input profile.
        return {
            class={class_type.LEV},hint=M.hint(row.key),device=1,action={command},
            arg={row.argument},arg_value={1},arg_lim={{axisMin[row.key],1}},gain={.1},
            relative={false},cycle=false,updatable=true,use_OBB=true,
        }
    end
    local both=row.kind~='button'
    return {
        class=both and{class_type.BTN,class_type.BTN}or{class_type.BTN},
        hint=M.hint(row.key),device=1,
        action=both and{command,command}or{command},stop_action=both and{command,command}or{command},
        arg={row.argument,row.argument},arg_value=both and{1,-1}or{1},
        arg_lim=both and{{0,1},{-1,0}}or{{0,1}},use_release_message=both and{true,true}or{true},
        animated=both and{false,false}or{true},animation_speed={16,16},updatable=true,use_OBB=true,
    }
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
