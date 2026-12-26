-- SPDX-License-Identifier: GPL-3.0-only
-- Measured click-only targets; does not invent pull animations or new circuits.
local rows=dofile(LockOn_Options.script_path..'Systems/BreakerPanelData.lua')
local M={rows=rows,commandBase=3600,closeCommandBase=3700,argumentBase=2000}
function M.lookup(command)
    if type(command)~='number'then return nil end
    local i=command-M.commandBase
    if i>=1 and i<=#rows and i%1==0 then return rows[i],1 end
    i=command-M.closeCommandBase
    if i>=1 and i<=#rows and i%1==0 then return rows[i],0 end
end
function M.bind(elements,device,translate)
    for i,row in ipairs(rows)do
        local detail=not row.group and'not independently modeled; no electrical effect'
            or(row.shared and'shared 'or'')..row.group..' group'
        elements[row.connector]={class={class_type.BTN,class_type.BTN},
            hint=translate('Breaker '..row.label..' — LMB OPEN / RMB CLOSED ('..detail..'; no animation)'),
            device=device,action={M.commandBase+i,M.closeCommandBase+i},
            stop_action={M.commandBase+i,M.closeCommandBase+i},stop_value={0,0},
            arg={M.argumentBase+i,M.argumentBase+i},arg_value={1,1},arg_lim={{0,1},{0,1}},
            use_release_message={true,true},
            animated={false,false},relative={false,false},updatable=false,use_OBB=true}
    end
end
return M
