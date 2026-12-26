-- SPDX-License-Identifier: GPL-3.0-only
-- Feed adapter: keep legacy-FM compatibility explicit, never write a source bus.
return function(name,upstream)
    local bus=get_param_handle(upstream or'DC_Bus_Voltage')
    local branch=get_param_handle('ELEC_'..name..'_VOLTAGE')
    local model=get_param_handle('ELEC_MODEL_SCHEMA')
    local open=get_param_handle('ELEC_CB_'..name..'_OPEN')
    return {get=function()
        if open:get()==1 then return 0 end
        local v=model:get()==1 and branch:get()or bus:get()
        return type(v)=='number'and v==v and v>=0 and v<=40 and v or 0
    end}
end
