-- Structural geometry/gating checks on actual emitted indicator elements.
-- This is not a DCS rasterizer, native stencil test or VR readability approval.
local root=AH6L_TEST_ROOT or'./'
local scripts=root..'Cockpit/Scripts/'
local function eq(a,b)assert(a==b,tostring(a)..' ~= '..tostring(b))end
local function near(a,b)assert(math.abs(a-b)<1e-9,tostring(a)..' ~= '..tostring(b))end
local function scene(file,side)
    local elements,byName={},{}
    local e=setmetatable({},{__index=_G});e._G=e
    e.LockOn_Options={script_path=scripts,common_script_path='MOCK_COMMON/'}
    e.AH6LMFD_SIDE=side;e.METERS=1;e.SetScale=function()end
    e.get_terrain_related_data=function()return 'Caucasus'end
    e.fontdescription_cmn={font_general_loc={default={96,146}}}
    e.h_clip_relations={COMPARE=1,REWRITE_LEVEL=2,INCREASE_IF_LEVEL=3}
    e.MakeMaterial=function(_,color)return color end
    e.MakeFont=function(_,color,name)return name end
    e.CreateElement=function(kind)return{kind=kind}end
    e.Add=function(element)
        assert(not byName[element.name],'Duplicate element '..element.name)
        elements[#elements+1]=element;byName[element.name]=element
    end
    e.dofile=function(path)
        if path:sub(1,12)=='MOCK_COMMON/'then return end
        return setfenv(assert(loadfile(path)),e)()
    end
    e.dofile(scripts..file)
    return elements,byName
end
local function param(element,name)
    for _,p in ipairs(element.element_params or{})do if p==name then return true end end
    return false
end
local function ancestors(element,byName,fn)
    fn(element)
    if element.parent_element and byName[element.parent_element]then ancestors(byName[element.parent_element],byName,fn)end
end
local function yPosition(element,byName)
    local y=0;ancestors(element,byName,function(e)y=y+(e.init_pos and e.init_pos[2]or 0)end);return y
end
local function shown(element,byName,values)
    local visible=true
    ancestors(element,byName,function(e)
        for _,c in ipairs(e.controllers or{})do
            if c[1]=='parameter_in_range'then
                local value=values[e.element_params[c[2]+1]]or 0
                if value<c[3]or value>c[4]then visible=false end
            end
        end
    end)
    return visible
end
local function checkDimmer(elements,byName,side,mirror,tgp)
    local p='AH6LMFDL_'..side..'_';local m='AH6LMFD_'..side..'_'
    local display=mirror..p
    local values={[m..'POWER']=1,[m..'UNFOLDED']=1,[m..'UI']=1,[m..'TGP']=1,[p..'DIM']=.85}
    local last={}
    for _,e in ipairs(elements)do
        if not tgp or param(e,m..'TGP')then
            if e.material then last[e.level]=e end
            for _,c in ipairs(e.controllers or{})do
                if c[1]=='opacity_using_parameter'then
                    local channel=e.element_params[c[2]+1]
                    if channel==p..'INK' then
                        assert(not tgp and e.change_opacity and not e.name:find('HSI_'))
                    elseif channel==p..'HAZE' then
                        assert(not tgp);eq(e.name,display..'HAZE_'..e.level)
                    elseif channel=='AH6LNAV_'..side..'_MAP_SHADE' then
                        assert(not tgp);eq(e.level,8);eq(e.h_clip_relation,1)
                    else eq(e.name,display..'DIM_'..e.level) end
                end
            end
        end
    end
    for _,level in ipairs(tgp and {8}or {7,8,9})do
        local shade=assert(byName[display..'DIM_'..level])
        eq(last[level],shade);eq(shade.kind,'ceMeshPoly')
        eq(shade.additive_alpha,false);eq(shade.change_opacity,true)
        eq(shade.h_clip_relation,1);eq(table.concat(shade.material,','),'0,0,0,255')
        eq(shade.controllers[2][1],'opacity_using_parameter')
        eq(shade.element_params[shade.controllers[2][2]+1],p..'DIM')
        near(shade.vertices[1][1],-.1016);near(shade.vertices[1][2],-.0762)
        near(shade.vertices[3][1],.1016);near(shade.vertices[3][2],.0762)
        if tgp then
            local video=byName[mirror..'TGP_live_scene_1']
            local origin=byName[shade.parent_element].init_pos
            for i=1,3 do near(origin[i],video.init_pos[i])end
        end
        eq(shown(shade,byName,values),true)
        for _,gate in ipairs({m..'POWER',m..'UNFOLDED',m..(tgp and'TGP'or'UI'),p..'DIM'})do
            local old=values[gate];values[gate]=0
            eq(shown(shade,byName,values),false);values[gate]=old
        end
    end
end
for side,name in ipairs({'PILOT','COPILOT'})do
    local elements,byName=scene('TGP/screen_page.lua',side-1)
    local p='AH6LMFDL_'..name..'_';local m='AH6LMFD_'..name..'_'
    checkDimmer(elements,byName,name,'',false)
    local nav='AH6LNAV_'..name..'_'
    local chart=assert(byName[nav..'CHART_SHADE'])
    near(chart.vertices[1][1],-.1016);near(chart.vertices[3][1],.1016)
    near(yPosition(chart,byName)+chart.vertices[1][2],-.0762)
    near(yPosition(chart,byName)+chart.vertices[3][2],.0762)
    local counts,finished={},false
    for _,e in ipairs(elements)do
        if e==chart then finished=true end
        if e.name==m..'NAV_HSD_TITLE' then assert(finished) end
        if e.kind=='ceTexPoly' and e.name:find(nav..'CHART_',1,true) then
            assert(not finished);eq(e.h_clip_relation,1);eq(e.level,8)
            local i=tonumber(e.name:match('CHART_(%d+)_'))
            counts[i]=(counts[i] or 0)+1
            local scale=math.abs(byName[e.parent_element].controllers[2][3])
            local distance=(e.controllers[1][4]-e.controllers[1][3])*.5*scale-e.vertices[2][1]
            assert(distance>=math.sqrt(.1016^2+.0802^2)-1e-9,'Rotated chart may leave a blank corner')
        end
    end
    for i=1,6 do eq(counts[i],i<=4 and 1649 or 237)end
    eq(byName[m..'VSD_SKY'].level,9);eq(byName[m..'VSD_GROUND'].level,9)
    local pad=assert(byName[p..'SCRATCH_ROOT'])
    assert(param(pad,'AH6LMFK_SCRATCH_AVAILABLE'))
    assert(param(pad,'AH6LMFK_SCRATCH_ACTIVE'))
    eq(pad.controllers[2][1],'parameter_in_range');eq(pad.controllers[2][2],1)
    local power,unfold=false,false
    ancestors(pad,byName,function(e)
        power=power or param(e,m..'POWER');unfold=unfold or param(e,m..'UNFOLDED')
        assert(not param(e,p..'MENU'),'Scratchpad must not be gated by menu')
    end)
    assert(power and unfold)
    local value=assert(byName[p..'SCRATCH_VALUE']);assert(param(value,'AH6LMFK_SCRATCH'))
    near(value.init_pos[1],0);eq(value.alignment,'CenterCenter')
    local status=assert(byName[p..'SCRATCH_STATUS']);assert(param(status,'AH6LMFK_'..name..'_STATUS'))
    assert(status.parent_element~=pad.name,'Operational notices must not depend on nonempty scratchpad')
    assert(param(byName[status.parent_element],'AH6LMFK_'..name..'_STATUS_VISIBLE'))
    local values={[m..'POWER']=1,[m..'UNFOLDED']=1,[m..'UI']=1,
        AH6LMFK_SCRATCH_AVAILABLE=1,AH6LMFK_SCRATCH_ACTIVE=1,['AH6LMFK_'..name..'_STATUS_VISIBLE']=1}
    for page=0,2 do
        values[m..'PAGE']=page
        eq(shown(pad,byName,values),page~=0);eq(shown(byName[status.parent_element],byName,values),page~=0)
        eq(shown(byName[p..'ALERT'],byName,values),true) -- aircraft alerts do not inherit TGP entry exclusion
    end
    values.AH6LMFK_SCRATCH_ACTIVE=0;eq(shown(pad,byName,values),false)
    local bg=byName[p..'SCRATCH_BG'];near(bg.vertices[1][2],-.066);near(bg.vertices[2][2],-.054)
    for _,text in ipairs({value,status})do
        local y=yPosition(text,byName);local half=text.stringdefs[1]/2
        assert(y-half>-.066 and y+half<-.054)
    end
    local alert=assert(byName[p..'ALERT']);near(alert.init_pos[2],-.071)
    for i=1,4 do near(byName[p..'KEY_B'..i].init_pos[2],-.071)end
    -- Every edited footer readout stays above the scratchpad's top edge.
    for _,short in ipairs({'HVR_BARO','GS','VS','NAV_DIST','NAV_TIME','HVR_DRIFT','HVR_HEIGHT'})do
        local text=assert(byName[m..'VSD_'..short])
        assert(yPosition(text,byName)-text.stringdefs[1]/2>-.054,short..' overlaps pad')
    end
    local hsi=byName[m..'VSD_HSI'];local bug=byName[m..'VSD_HSI_BUG_MARK']
    local maxRadius=0
    for _,v in ipairs(bug.vertices)do maxRadius=math.max(maxRadius,math.sqrt(v[1]^2+v[2]^2))end
    assert(hsi.init_pos[2]-maxRadius-(bug.width or 0)/2>-.054,'Rotating HSI bug overlaps pad')
    assert(not byName[m..'NAV_FILTER'],'Cycling FILTER must not create a subpage')
    local facilities=assert(byName[m..'NAV_FAC']);assert(param(facilities,'AH6LNAV_'..name..'_PAGE_ID'))
    local gate=facilities.controllers[1];assert(gate[3]<7 and gate[4]>7)
    -- No old modal entry/other-head-focus overlay survives.
    assert(not byName[m..'NAV_ENTRY']);assert(not byName[m..'SYS_EDIT'])
    assert(byName[m..'SYS_ENG_OIL_TEMP'])
    assert(not byName[m..'SYS_ENG_XMSN_PRESS']and not byName[m..'SYS_ENG_TAIL_TEMP'])
    for _,row in ipairs({{'ELEC_DC_V','ELEC_DC_V_NUM'},{'ELEC_GEN_ROW','ELEC_GEN_ROW'},
        {'ELEC_BATT_A','ELEC_BATT_A_NUM'},{'ELEC_NOTE','ELEC_NOTE'},
        {'OIL_ENGINE_P','OIL_TABLE_ENGINE_P_NUM'},{'OIL_ENGINE_T','OIL_TABLE_ENGINE_T_NUM'},
        {'OIL_MAIN_P','OIL_TABLE_MAIN_P_NUM'},{'OIL_MAIN_T','OIL_TABLE_MAIN_T_NUM'},
        {'OIL_TAIL_T','OIL_TABLE_TAIL_T_NUM'},
        {'XMSN_DRIVE','XMSN_DRIVE'},{'OIL_MAIN_Q','OIL_TABLE_MAIN_Q_NUM'},
        {'OIL_TAIL_Q','OIL_TABLE_TAIL_Q_NUM'},{'OIL_NOTE','OIL_TABLE_NOTE'}})do
        local text=assert(byName[m..'SYS_'..row[1]])
        assert(param(text,'AH6LSYS_'..row[2]))
        assert(yPosition(text,byName)-text.stringdefs[1]/2>-.054,'Monitor overlaps scratchpad')
    end
    for _,key in ipairs({'GEN','BATT','EXT','DC','RADIO','AC115','AC26'})do
        local volts=assert(byName[m..'SYS_ELEC_'..key..'_V'])
        local amps=assert(byName[m..'SYS_ELEC_'..key..'_A'])
        near(volts.init_pos[1],.012);near(amps.init_pos[1],.065)
        near(volts.init_pos[2],amps.init_pos[2]);eq(volts.alignment,'RightCenter');eq(amps.alignment,'RightCenter')
        assert(volts.stringdefs[1]>=.006 and amps.stringdefs[1]>=.006,'Numerics must remain legible')
        for _,cell in ipairs({{'V',volts,'%.1f'},{'A',amps,key=='BATT'and'%+.1f'or'%.1f'}})do
            local source='AH6LSYS_ELEC_'..key..'_'..cell[1]
            assert(param(cell[2],source..'_NUM'));eq(cell[2].formats[1],cell[3])
            assert(not cell[2].formats[1]:find('=',1,true)and cell[2].formats[1]~='%s',
                'Numeric cells must not use unsafe numeric-looking text/equals markers')
            local missing=assert(byName[m..'SYS_ELEC_'..key..'_'..cell[1]..'_NA'])
            eq(missing.value,'---');near(missing.init_pos[1],cell[2].init_pos[1]);near(missing.init_pos[2],cell[2].init_pos[2])
            for flag=0,1 do
                local visibility={[m..'POWER']=1,[m..'UNFOLDED']=1,[m..'UI']=1,[m..'PAGE']=2,
                    ['AH6LSYS_'..name..'_PAGE']=7,[source..'_VALID']=flag}
                eq(shown(cell[2],byName,visibility),flag==1)
                eq(shown(missing,byName,visibility),flag==0)
            end
        end
        local label=byName[m..'SYS_ELEC_'..key..'_ROW']
        if key=='DC'or key=='RADIO'or key=='AC115'or key=='AC26'then
            assert(not param(label,'AH6LSYS_ELEC_'..key..'_ROW'))
            for _,c in ipairs(label.controllers or{})do assert(c[1]~='text_using_parameter')end
        end
        -- Conservative nominal glyph bounds: longest row label, voltage, signed current.
        local labelRight=-.065+10*.0052*.84
        local voltsLeft=.012-5*volts.stringdefs[1]*.84
        local ampsLeft=.065-6*amps.stringdefs[1]*.84
        assert(labelRight<voltsLeft and .012<ampsLeft,'Electrical columns overlap')
    end
    for _,key in ipairs({'ENGINE','MAIN','TAIL'})do
        local pressure=byName[m..'SYS_OIL_'..key..'_P']
        local temp=byName[m..'SYS_OIL_'..key..'_T']
        local quantity=byName[m..'SYS_OIL_'..key..'_Q']
        near(pressure.init_pos[1],0);near(temp.init_pos[1],.032);near(quantity.init_pos[1],.065)
        near(pressure.init_pos[2],temp.init_pos[2]);near(temp.init_pos[2],quantity.init_pos[2])
        assert(pressure.stringdefs[1]>=.006 and temp.stringdefs[1]>=.006)
        local label=byName[m..'SYS_OIL_'..key..'_LABEL']
        assert(-.065+6*label.stringdefs[1]*.84<0-6*pressure.stringdefs[1]*.84,'Oil label/pressure columns overlap')
        assert(0<.032-5*temp.stringdefs[1]*.84 and .032<.065-3*quantity.stringdefs[1]*.84,'Oil numeric columns overlap')
        for _,cell in ipairs({{'P',pressure},{'T',temp},{'Q',quantity}})do
            local number=cell[2]
            if key=='TAIL'and cell[1]=='P'then
                eq(number.value,'N/A');assert(not param(number,'AH6LSYS_OIL_TABLE_TAIL_P_NUM'))
                for _,controller in ipairs(number.controllers or{})do
                    assert(controller[1]~='text_using_parameter')
                end
                assert(not byName[m..'SYS_OIL_TAIL_P_NA'])
            else
                local source='AH6LSYS_OIL_TABLE_'..key..'_'..cell[1]
                assert(param(number,source..'_NUM'))
                eq(number.formats[1],cell[1]=='Q'and'%.0f'or'%.1f')
                local missing=assert(byName[m..'SYS_OIL_'..key..'_'..cell[1]..'_NA'])
                eq(missing.value,'---');near(missing.init_pos[1],number.init_pos[1]);near(missing.init_pos[2],number.init_pos[2])
                for flag=0,1 do
                    local visibility={[m..'POWER']=1,[m..'UNFOLDED']=1,[m..'UI']=1,[m..'PAGE']=2,
                        ['AH6LSYS_'..name..'_PAGE']=8,[source..'_VALID']=flag}
                    eq(shown(number,byName,visibility),flag==1);eq(shown(missing,byName,visibility),flag==0)
                end
            end
        end
    end
    eq(byName[m..'SYS_ELEC_HEADER_A'].value,'A')
    assert(byName[m..'SYS_ELEC_NOTE'].material:find('FONT_yellow',1,true))
    for _,key in ipairs({'NR','N2'})do
        local normal=assert(byName[m..'SYS_XMSN_'..key])
        local caution=assert(byName[m..'SYS_XMSN_'..key..'_CAUTION'])
        assert(normal.stringdefs[1]>.0054 and normal.stringdefs[1]<=.0065,'RPM enlargement must remain modest')
        near(normal.stringdefs[1],caution.stringdefs[1]);near(normal.init_pos[1],caution.init_pos[1])
        near(normal.init_pos[2],caution.init_pos[2]);assert(param(caution,'AH6LSYS_'..key))
        assert(normal.material:find('FONT_white',1,true));assert(caution.material:find('FONT_yellow',1,true))
        assert(yPosition(normal,byName)-normal.stringdefs[1]/2>-.054)
        for flag=0,1 do
            local visibility={[m..'POWER']=1,[m..'UNFOLDED']=1,[m..'UI']=1,[m..'PAGE']=2,
                ['AH6LSYS_'..name..'_PAGE']=8,['AH6LSYS_XMSN_'..key..'_CAUTION']=flag}
            eq(shown(normal,byName,visibility),flag==0);eq(shown(caution,byName,visibility),flag==1)
            visibility[m..'PAGE']=1
            eq(shown(normal,byName,visibility),false);eq(shown(caution,byName,visibility),false)
        end
    end
    local nr,n2=byName[m..'SYS_XMSN_NR'],byName[m..'SYS_XMSN_N2']
    assert(nr.init_pos[1]+10*nr.stringdefs[1]*.84<n2.init_pos[1]-10*n2.stringdefs[1]*.84,
        'Larger full NR/N2 labels must not overlap')
    eq(byName[m..'SYS_OIL_HEADER_P'].value,'PSI');eq(byName[m..'SYS_OIL_HEADER_T'].value,'TEMP C')
    eq(byName[m..'SYS_OIL_HEADER_Q'].value,'QTY% EST')
    for _,row in ipairs({{'ELEC',7},{'XMSN',8}})do
        local node=assert(byName[m..'SYS_'..row[1]])
        assert(param(node,'AH6LSYS_'..name..'_PAGE'))
        local c=node.controllers[1];assert(c[3]<row[2]and c[4]>row[2])
        local base=assert(byName[node.parent_element]);local controller=base.controllers[2]
        assert(controller[3]<row[2]and controller[4]>row[2],'New page excluded by systems base gate')
    end
end

-- Actual shared TGP composition emits both native head copies. Check footer
-- shifting and full-aperture video without changing camera geometry/crop.
local elements,byName=scene('TGP/dual_page.lua')
for _,prefix in ipairs({'','AH6LCOPILOT_'})do
    local side=prefix==''and'COPILOT'or'PILOT'
    local display=prefix..'AH6LMFDL_'..side..'_'
    checkDimmer(elements,byName,side,prefix,true)
    assert(not byName[display..'SCRATCH_ROOT']);assert(not byName[display..'SCRATCH_STATUS_ROOT'])
    assert(not byName[display..'SCRATCH_VALUE']);assert(not byName[display..'SCRATCH_BG'])
    assert(byName[display..'ALERT']);assert(byName[display..'NOTICE'])
    local function get(name)return assert(byName[prefix..name],prefix..name)end
    local tape=get('TGP_compass_tape')
    for _,name in ipairs({'TGP_lock_1','TGP_range','TGP_laser_1','TGP_heading_M','TGP_heading_invalid'})do
        local text=get(name);local y=text.init_pos[2]
        -- Top-level dual origins include only a horizontal head offset here.
        assert(y-text.stringdefs[1]/2>-.054,name..' overlaps scratchpad')
    end
    local tick=get('TGP_compass_tick_90_L')
    for _,v in ipairs(tick.vertices)do assert(v[2]+tape.init_pos[2]>-.054)end
    for channel=1,2 do
        local video=get('TGP_live_scene_'..channel)
        near(video.vertices[1][1],-.1016);near(video.vertices[1][2],.0762)
        near(video.vertices[3][1],.1016);near(video.vertices[3][2],-.0762)
        eq(video.material,'render_target_1')
    end
end
print('Both heads: centred/idle-hidden entry, TGP exclusion with alerts retained, facility browser and unchanged video aperture passed')
