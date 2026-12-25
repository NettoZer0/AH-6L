-- SPDX-License-Identifier: GPL-3.0-only
local prefix='AH6LMFDL_'..(AH6LMFD_SIDE==1 and'COPILOT'or'PILOT')..'_'
local handles={};for _,n in ipairs({'MODE','SYM_KNOB','PNL','BRT','CONT'})do handles[n]=get_param_handle(prefix..n)end
local brightness=get_param_handle('AH6LCAMERA_BRIGHTNESS')
local contrast=get_param_handle('AH6LCAMERA_CONTRAST')
local side=AH6LMFD_SIDE==1 and'COPILOT'or'PILOT'
local installed=get_param_handle('AH6L_AVIONICS_KIT')
local unfolded=get_param_handle('AH6LMFD_'..side..'_UNFOLDED')
local page=get_param_handle('AH6LMFD_'..side..'_PAGE')
local layout=dofile(LockOn_Options.script_path..'../Scripts/MFDL/layout.lua')
local picking=dofile(LockOn_Options.script_path..'../Scripts/Modern/installation.lua').picking
local hinges=picking({'AH6LL_PNT_FOLD_NUT','AH6LL_'..layout.fold_hinge_connector})
local names={}
for _,control in ipairs(layout.controls)do names[#names+1]='AH6LL_PNT_'..control.key end
local bezel=picking(names)
local detents=dofile(LockOn_Options.script_path..'../Scripts/MFDL/rig.lua')[side].mode_detent_arguments
assert(detents,'Saved-model selector detent contract required')
function AH6LMFDL_DRAW()
    -- The fixed hinge stays clickable while folded. Refresh the moving
    -- controls only after this head reaches its open position.
    local fitted=installed:get()==1
    hinges(fitted)
    bezel(fitted and unfolded:get()==1)
    local mode=handles.MODE:get();local selector=mode<.25 and detents.OFF or mode<.75 and detents.NT or detents.DAY
    local camera=page:get()==0
    return selector,handles.SYM_KNOB:get(),camera and brightness:get()/100 or handles.BRT:get(),
        handles.PNL:get(),camera and contrast:get()/100 or handles.CONT:get(),handles.PNL:get()
end
