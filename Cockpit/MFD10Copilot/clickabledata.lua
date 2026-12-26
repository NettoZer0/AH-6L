AH6LMFD_SIDE=1
-- SPDX-License-Identifier: GPL-3.0-only
elements={}
if get_aircraft_type()~='AH-6L'then return end
if not dofile(LockOn_Options.script_path..'../Scripts/Modern/installation.lua').enabled()then return end
local spec=dofile(LockOn_Options.script_path..'../Scripts/MFDL/layout.lua')
local bindings=dofile(LockOn_Options.script_path..'../Scripts/MFDL/bindings.lua')
local side=AH6LMFD_SIDE==1 and 2 or 1
cursor_mode={CUMODE_CLICKABLE=0,CUMODE_CLICKABLE_AND_CAMERA=1,CUMODE_CAMERA=2}
clickable_mode_initial_status=cursor_mode.CUMODE_CLICKABLE
use_pointer_name=true;direction=1;cyclic_by_default=false
for i,row in ipairs(spec.controls)do
    elements['AH6LL_PNT_'..row.key]=bindings.clickable(row,spec.raw_bases[side]+i)
end
elements.AH6LL_PNT_FOLD_NUT={class={class_type.BTN},hint='MFD-L - Fold / Unfold (fixed upper hinge fastener)',
    device=1,action={spec.fold_raw[side]},stop_action={spec.fold_raw[side]},arg={930},arg_value={1},arg_lim={{0,1}},
    use_release_message={true},animated={false},updatable=true,use_OBB=true,
    side={{BOX_SIDE_X_top,BOX_SIDE_X_bottom,BOX_SIDE_Y_top,BOX_SIDE_Y_bottom,BOX_SIDE_Z_top,BOX_SIDE_Z_bottom}}}
if spec.fold_hinge_connector then
    elements['AH6LL_'..spec.fold_hinge_connector]={class={class_type.BTN},hint='MFD-L - Fold / Unfold (upper hinge assembly)',
        device=1,action={spec.fold_raw[side]},stop_action={spec.fold_raw[side]},arg={930},arg_value={1},arg_lim={{0,1}},
        use_release_message={true},animated={false},updatable=true,use_OBB=true,
        side={{BOX_SIDE_X_top,BOX_SIDE_X_bottom,BOX_SIDE_Y_top,BOX_SIDE_Y_bottom,BOX_SIDE_Z_top,BOX_SIDE_Z_bottom}}}
end
