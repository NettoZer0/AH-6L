-- SPDX-License-Identifier: GPL-3.0-only
-- Candidate labels use the exact same physical schema as keys and connectors.
local M={}
-- Dim the finished picture once, including overlapping strokes, both font
-- passes and the local copy of the shared camera image. Compare only: each
-- pixel belongs to one stencil level (fallback 7, page/video 8, attitude 9).
local function dimmer(prefix,parent,onlyTGP,w,h)
    local black=MakeMaterial(nil,{0,0,0,255})
    local grey=MakeMaterial(nil,{95,95,95,255})
    for level=onlyTGP and 8 or 7,onlyTGP and 8 or 9 do
        if not onlyTGP then
            local haze=CreateElement'ceMeshPoly'
            haze.name=prefix..'HAZE_'..level;haze.parent_element=parent
            haze.vertices={{-w,-h},{-w,h},{w,h},{w,-h}};haze.indices={0,1,2,0,2,3}
            haze.material=grey;haze.collimated=false;haze.additive_alpha=false;haze.change_opacity=true
            haze.h_clip_relation=h_clip_relations.COMPARE;haze.level=level
            haze.element_params={prefix..'HAZE'}
            haze.controllers={{'parameter_in_range',0,.001,1.1},{'opacity_using_parameter',0}}
            Add(haze)
        end
        local e=CreateElement'ceMeshPoly'
        e.name=prefix..'DIM_'..level;e.parent_element=parent
        e.vertices={{-w,-h},{-w,h},{w,h},{w,-h}};e.indices={0,1,2,0,2,3}
        e.material=black;e.collimated=false;e.additive_alpha=false;e.change_opacity=true
        e.h_clip_relation=h_clip_relations.COMPARE;e.level=level
        e.element_params={prefix..'DIM'}
        e.controllers={{'parameter_in_range',0,.001,1.1},{'opacity_using_parameter',0}}
        Add(e)
    end
end
function M.draw(side,parent,onlyTGP,w,h)
    local spec=dofile(LockOn_Options.script_path..'MFDL/layout.lua');local p='AH6LMFDL_'..side..'_'
    local mfd='AH6LMFD_'..side..'_'
    local palette=dofile(LockOn_Options.script_path..'Modern/palette.lua')
    local menuWhite={255,255,255,255}
    local Fonts=dofile(LockOn_Options.script_path..'Modern/display_fonts.lua')
    local tint=Fonts.ink(p)
    local font=Fonts.make(menuWhite,p..'FONT')
    local menuFont=Fonts.make(onlyTGP and menuWhite or palette.menu,p..'MENU_FONT')
    local ink=MakeMaterial(nil,menuWhite)
    local yellow=Fonts.make(palette.yellow,p..'YELLOW_FONT')
    local black=MakeMaterial(nil,{0,0,0,235})
    local root=CreateElement'ceSimple';root.name=p..'SOFTKEY_ROOT';root.parent_element=parent;root.collimated=false
    root.element_params={mfd..'POWER',mfd..'UNFOLDED'}
    root.controllers={{'parameter_in_range',0,.5,1.5},{'parameter_in_range',1,.5,1.5}};Add(root)
    local function text(name,param,x,y,align,owner,material,size)
        -- Yellow TGP notices get the same two coincident passes as sensor text.
        -- White/gray menus and non-TGP information remain single-pass.
        local offsets=onlyTGP and material==yellow and{{0,0},{0,0}}or{{0,0}}
        for i,offset in ipairs(offsets)do
            local e={};e.name=p..name..(i==1 and''or('_ink'..i))
            e.parent_element=owner or root.name;e.collimated=false
            e.material=material or font;e.formats={'%s'};e.init_pos={x+offset[1],y+offset[2],0};e.alignment=align or'CenterCenter'
            e.stringdefs={size or .0064,(size or .0064)*.5,0,0}
            e.element_params={param};e.controllers={{'text_using_parameter',0,0}}
            e.h_clip_relation=h_clip_relations.COMPARE;e.level=8;e.additive_alpha=false;e.use_mipfilter=false
            if not onlyTGP and material==menuFont then
                tint(e.name,true,e.element_params,e.controllers,true,function(id,a,c,colour)
                    e.name=id;e.element_params=a;e.controllers=c;e.change_opacity=true
                    Fonts.add(e,colour or menuFont)
                end)
            else Fonts.add(e,material or font) end
        end
    end
    for _,row in ipairs(spec.controls)do
        if row.kind=='button'then
            local key=row.key;local edge=key:sub(1,1)
            local x=edge=='L'and-.099 or edge=='R'and .099 or row.xz[1]
            local y=edge=='B'and-.071 or row.xz[2]
            local align=edge=='L'and'LeftCenter'or edge=='R'and'RightCenter'or'CenterCenter'
            -- Gray menus give priority to white readouts except on TGP, where
            -- menus stay white against the yellow sensor information.
            text('KEY_'..key,p..key,x,y,align,nil,menuFont)
            local page=({B1=2,B2=0,B3=1})[key]
            if page then
                local e=CreateElement'ceMeshPoly';e.name=p..'ACTIVE_'..key;e.parent_element=root.name;e.collimated=false
                -- Hollow selected-page box; no fill over the label or video.
                -- Inset from the native screen's bevel/stencil: the old bottom
                -- edge at -.0758 is clipped despite lying in the nominal aperture.
                local left,right,bottom,top=x-.010,x+.010,-.0743,-.0678
                -- At ~200 screen pixels across the MFD, thinner subpixel edges
                -- disappear under native rasterization. Keep every side >1 px.
                local thickness=.0012;local vertices,indices={},{}
                local function bar(x1,y1,x2,y2)
                    local n=#vertices
                    for _,v in ipairs({{x1,y1},{x2,y1},{x2,y2},{x1,y2}})do vertices[#vertices+1]=v end
                    for _,i in ipairs({0,1,2,0,2,3})do indices[#indices+1]=n+i end
                end
                bar(left,bottom,right,bottom+thickness);bar(left,top-thickness,right,top)
                bar(left,bottom+thickness,left+thickness,top-thickness)
                bar(right-thickness,bottom+thickness,right,top-thickness)
                e.vertices=vertices;e.indices=indices;e.material=ink;e.additive_alpha=false
                e.element_params={mfd..'PAGE'};e.controllers={{'parameter_in_range',0,page-.1,page+.1}}
                e.h_clip_relation=h_clip_relations.COMPARE;e.level=8;Add(e)
            end
        end
    end
    if not onlyTGP then
        local settings=CreateElement'ceSimple';settings.name=p..'DISPLAY_SETTINGS';settings.parent_element=root.name;settings.collimated=false
        settings.element_params={p..'MENU',mfd..'PAGE'}
        settings.controllers={{'parameter_in_range',0,.9,1.1},{'parameter_in_range',1,1.9,2.1}};Add(settings)
        local bg=CreateElement'ceMeshPoly';bg.name=p..'SETTINGS_BG';bg.parent_element=settings.name;bg.collimated=false
        bg.vertices={{-.066,-.050},{-.066,.043},{.066,.043},{.066,-.050}};bg.indices={0,1,2,0,2,3};bg.material=black
        -- FLT's attitude window has already raised its local stencil to 9.
        -- Rewrite the settings rectangle to 8 or both menu text and backdrop
        -- disappear inside that window despite correct MENU telemetry.
        bg.h_clip_relation=h_clip_relations.REWRITE_LEVEL;bg.level=8;bg.additive_alpha=false;Add(bg)
        text('DISPLAY_TITLE',p..'DISPLAY_TITLE',0,.033,'CenterCenter',settings.name)
        text('DISPLAY_INFO',p..'DISPLAY_INFO',0,.005,'CenterCenter',settings.name)
    else
        text('NOTICE',p..'NOTICE',0,.046,'CenterCenter',nil,yellow)
        local list=CreateElement'ceSimple';list.name=p..'TARGET_OVERLAY';list.parent_element=root.name;list.collimated=false
        list.element_params={p..'MENU'};list.controllers={{'parameter_in_range',0,1.9,2.1}};Add(list)
        local bg=CreateElement'ceMeshPoly';bg.name=p..'TARGET_BG';bg.parent_element=list.name;bg.collimated=false
        bg.vertices={{-.002,-.041},{-.002,.037},{.068,.037},{.068,-.041}};bg.indices={0,1,2,0,2,3}
        bg.material=black;bg.h_clip_relation=h_clip_relations.COMPARE;bg.level=8;bg.additive_alpha=false;Add(bg)
        for i=1,8 do text('TARGET_ROW'..i,p..'TARGET_ROW'..i,.001,.031-(i-1)*.009,'LeftCenter',list.name)end
    end
    if not onlyTGP then
        -- Entry belongs on FLT/HSD only. Do not emit it into native TGP pages;
        -- also gate PAGE here for the common UI's NO TGP fallback presentation.
        local entry=CreateElement'ceSimple';entry.name=p..'ENTRY_ROOT';entry.parent_element=root.name;entry.collimated=false
        entry.element_params={mfd..'PAGE'};entry.controllers={{'parameter_in_range',0,.5,2.5}};Add(entry)
        local pad=CreateElement'ceSimple';pad.name=p..'SCRATCH_ROOT';pad.parent_element=entry.name;pad.collimated=false
        pad.element_params={'AH6LMFK_SCRATCH_AVAILABLE','AH6LMFK_SCRATCH_ACTIVE'}
        pad.controllers={{'parameter_in_range',0,.5,1.5},{'parameter_in_range',1,.5,1.5}};Add(pad)
        local padBG=CreateElement'ceMeshPoly';padBG.name=p..'SCRATCH_BG';padBG.parent_element=pad.name;padBG.collimated=false
        padBG.vertices={{-.096,-.066},{-.096,-.054},{.096,-.054},{.096,-.066}};padBG.indices={0,1,2,0,2,3}
        padBG.material=MakeMaterial(nil,{0,0,0,255});padBG.h_clip_relation=h_clip_relations.COMPARE;padBG.level=8;padBG.additive_alpha=false;Add(padBG)
        text('SCRATCH_VALUE','AH6LMFK_SCRATCH',0,-.0625,'CenterCenter',pad.name,font,.0058)
        -- Real validation/system notices remain readable after the pad clears.
        local status=CreateElement'ceSimple';status.name=p..'SCRATCH_STATUS_ROOT';status.parent_element=entry.name;status.collimated=false
        status.element_params={'AH6LMFK_'..side..'_STATUS_VISIBLE'};status.controllers={{'parameter_in_range',0,.5,1.5}};Add(status)
        local statusBG=CreateElement'ceMeshPoly';statusBG.name=p..'SCRATCH_STATUS_BG';statusBG.parent_element=status.name;statusBG.collimated=false
        statusBG.vertices={{-.096,-.0592},{-.096,-.054},{.096,-.054},{.096,-.0592}};statusBG.indices={0,1,2,0,2,3}
        statusBG.material=MakeMaterial(nil,{0,0,0,255});statusBG.h_clip_relation=h_clip_relations.COMPARE;statusBG.level=8;statusBG.additive_alpha=false;Add(statusBG)
        text('SCRATCH_STATUS','AH6LMFK_'..side..'_STATUS',0,-.0566,'CenterCenter',status.name,yellow,.0044)
    end
    -- Common powered/unfolded root, deliberately NOT gated by PAGE or MENU.
    -- Shared source and simulation-time phase keep both crew displays in sync.
    text('ALERT','AH6LSYS_ALERT',0,-.071,'CenterCenter',nil,yellow)
    dimmer(p,root.name,onlyTGP,w,h)
end
return M
