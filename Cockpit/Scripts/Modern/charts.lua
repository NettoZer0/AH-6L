-- Use the active terrain's installed textures. The indicator environment
-- cannot enumerate ZIP members. Each block is 8x8; partial blocks store
-- one hex byte per southward row, bit 0 at the western edge.
local M={}
local marianas='aa-1 aa-2:fefeffffffffffff aa00:3f3f3f3f1f1f1f1f ab-1 ab-2:fefefefefefefefe ab00:3f3f3f3f3f3f3f3f xab-1 xab-2 xab00:1f0f0f0f0f0f0f0f'
local coverage={
    Caucasus={'aa00:00c0ffffffffffff aa01:e0ffffffffffffff xab00 xab01',[[
        aa-1 aa-2:e0e0000000808080 aa-3:f8f8f8f8f8f8f8f8 aa00 aa01:00ffffffffffffff aa02:f8fefefefefefefe aa03 aa04:1f1f3f3f3f3f3f3f
        ab-1 ab-2 ab-3:f0f0f0f8f8f8f8f8 ab00 ac-1:00000000ffffffff ac-2:00000000ffffffff ac-3:00000000f0f0f0f0 ac00:00000000ffffffff
        xab-1:f8f8f8f8f8f0e000 xab00:ff3f3f1f07030000 xab01:ffe0e0e0e0e0e0e0 xab02:3f3f3f3f7c700000 xab03 xab04:3f3f3f3fffffffff
        xab05:000000c0ffffffff xac03:fefcf8e0c0000000 xac04 xac05 xac06:0101010303030303 xad04 xad05 xad06:0303030707070707
        xae04 xae05:ff3f000101010103]]},
    GermanyColdWar={'aa-1 aa-2 aa-3 xab-1 xab-2 xab-3 xac-1 xac-2 xac-3'},
    Kola={[[aa-1 aa-2 aa-3 aa00 aa01 aa02 aa03 ab-1 ab-2 ab-3 ab00 ab01 ab02 ab03 ac-1 ac-2 ac-3 ac00 ac01 ac02 ac03
        xab-1 xab-2 xab-3 xab00 xab01 xab02 xab03 xac-1 xac-2 xac-3 xac00 xac01 xac02 xac03]]},
    MarianaIslands={marianas},MarianasWWII={marianas},
    Nevada={[[aa-1:0000000000003fff aa-2:000000000000fefe aa00:000000000000007f xab-1 xab-2:fefefefefefefefe
        xab00:3f3f3f3f3f3f3f3f xac-1:ffffffffffffff00 xac-2:fefefefefefefe00 xac00:3f3f3f3f3f3f3f00]],[[
        aa-1 aa-2 aa-3 aa-4:f0f0f0f0f0f0ffff aa-5:00000000000cfcfe aa00:0f0f0f0f0f0fffff aa01:0000000000e0ffff aa02:0000000000ffffff
        xab-1 xab-2 xab-3 xab-4 xab-5:fefefefefefefefe xab00 xab01:ffffffffff7f7fff xab02:ffffffffff000000
        xac-1 xac-2 xac-3 xac-4 xac-5:fefefefefefefefe xac00 xac01 xac02:000080ffffffffff
        xad-1 xad-2 xad-3 xad-4 xad-5:fefeffffffffffff xad00 xad01 xad02 xae-1 xae-2 xae-3 xae-4:fffff8f8f8f8f8f8 xae00 xae01 xae02
        xaf-1:ff00000000000000 xaf-2:ff00000000000000 xaf-3:ff7f7f7f7f7f7f7f xaf-4:f8f8f8f8f8f8f8f8 xaf00:fff0f0f0f0f0e0e0 xaf01:ffffffffffffff1f xaf02:0301010101010100]]},
    PersianGulf={'aa-1 aa00 xab-1 xab00:ffffffff7f7f7f7f'},
    Syria={'aa-1 aa00 xab-1 xab00'},
}
local theaters={
    Caucasus={'Caucasus','64m','1M','16m_','0.25M'},
    Nevada={'Nevada','m64_','1M','m16_','0.25M'},
    GermanyCW={'GermanyColdWar','64m'},Kola={'Kola','32m_'},
    Syria={'Syria','64m'},PersianGulf={'PersianGulf','64m'},
    MarianaIslands={'MarianaIslands','64m_'},MarianaIslandsWWII={'MarianasWWII','64m_'},
}
local function theater()
    if not get_terrain_related_data then return end
    for _,key in ipairs({'name','id','beacons','beaconsFile'}) do
        local ok,value=pcall(get_terrain_related_data,key)
        if ok and type(value)=='string' then
            local name=value:gsub('\\','/'):match('[Tt]errains/([^/]+)') or value
            for id,t in pairs(theaters) do
                if name:lower()==id:lower() or name:lower()==t[1]:lower() then return t end
            end
        end
    end
end
local function archives(t,folder)
    local base='Mods/terrains/'..t[1]..'/RasterCharts/'
    if not folder then return {base..'rasterCharts.zip'} end
    local paths={}
    local dir=base..folder..'/'
    if lfs and lfs.dir then
        for file in lfs.dir(dir) do
            if file:lower():match('^[%w_%-]+%.zip$') then paths[#paths+1]=dir..file end
        end
    end
    table.sort(paths)
    return paths
end
local function note(text)
    if log and log.write then log.write('AH6L_CHART',log.INFO or 3,text) end
end
function M.mount()
    local t=theater()
    if not t or type(mount_vfs_texture_path)~='function' then return end
    local count=0
    for i=2,#t,2 do
        for _,file in ipairs(archives(t,t[i+1])) do
            if pcall(mount_vfs_texture_path,file) then count=count+1 end
        end
    end
    note(t[1]..' chart archives='..count)
end
function M.tile(name,prefix)
    if name:sub(1,#prefix)~=prefix then return end
    local south,letter,col,row,east=name:sub(#prefix+1):match('^(x?)a([a-z])(%-?%d+)_x([0-7])_z([0-7])%.tif%.dds$')
    if not letter then return end
    local block=letter:byte()-97
    local step=tonumber(prefix:match('%d+'))*1024
    local n=south=='x' and (-(block-1)*8-tonumber(row)-.5) or (block*8+7.5-tonumber(row))
    return {name=name,north=n*step,east=(tonumber(col)*8+tonumber(east)+.5)*step,step=step}
end
local function catalogue(t,index)
    local tiles={}
    for block,mask in coverage[t[1]][index/2]:gmatch('(x?a[a-z]%-?%d+):?(%x*)') do
        for row=0,7 do
            local bits=tonumber(mask:sub(row*2+1,row*2+2),16) or 255
            for col=0,7 do
                if math.floor(bits/2^col)%2==1 then
                    local name=t[index]..block..'_x'..row..'_z'..col..'.tif.dds'
                    tiles[#tiles+1]=M.tile(name,t[index])
                end
            end
        end
    end
    return tiles
end
function M.draw(D,parent,p,map)
    local t=theater()
    if not t then return end
    local tiles=catalogue(t,2)
    local fine=t[4] and catalogue(t,4) or {}
    note(p..t[1]..' base='..#tiles..' detail='..#fine)
    if #tiles==0 and #fine==0 then return end
    local gate=D.root('CHART',parent,{p..'MAP_ON'},{{'parameter_in_range',0,.5,1.5}})
    -- Use the head's full level-8 aperture. The chart rotates about ownship,
    -- so the furthest screen corner determines culling at every heading.
    local layout=dofile(LockOn_Options.script_path..'TGP/layout.lua')
    local w,h=layout.sw/2,layout.sh/2
    local y0=-map.MAP_CENTER_Y
    local extent=math.sqrt(w*w+(h+math.abs(y0))^2)/map.MAP_RADIUS
    local rotate=D.root('CHART_ROTATE',gate,{p..'MAP_ANGLE'},{{'rotate_using_parameter',0,1}})
    local materials={}
    local function render(tile,owner,scale,index,radius)
        local x,y=tile.east,tile.north
        local half=tile.step*.5*scale
        local e=CreateElement'ceTexPoly'
        e.name=p..'CHART_'..index..'_'..tile.name:gsub('%W','_')
        e.parent_element=owner;e.collimated=false;e.additive_alpha=false
        e.vertices={{-half,half},{half,half},{half,-half},{-half,-half}}
        e.indices={0,1,2,0,2,3};e.tex_coords={{0,0},{1,0},{1,1},{0,1}}
        e.init_pos={x*scale,y*scale,0}
        if not materials[tile.name] then materials[tile.name]=MakeMaterial(tile.name,{170,170,170,255}) end
        e.material=materials[tile.name];e.level=8;e.h_clip_relation=h_clip_relations.COMPARE
        local limit=radius*extent+tile.step*.5
        e.element_params={p..'MAP_E',p..'MAP_N'}
        e.controllers={{'parameter_in_range',0,x-limit,x+limit},{'parameter_in_range',1,y-limit,y+limit}}
        Add(e)
    end
    for i,nm in ipairs(map.RANGES) do
        local radius=nm*1852
        local scale=map.MAP_RADIUS/radius
        local pan=D.root('CHART_SCALE'..i,rotate,{p..'MAP_RANGE',p..'MAP_E',p..'MAP_N'},
            {{'parameter_in_range',0,i-.1,i+.1},{'move_left_right_using_parameter',1,-scale},
             {'move_up_down_using_parameter',2,-scale}})
        for _,tile in ipairs(tiles) do render(tile,pan,scale,i,radius) end
        if nm<=10 or #tiles==0 then
            for _,tile in ipairs(fine) do render(tile,pan,scale,i,radius) end
        end
    end
    -- Uniform attenuation behind the symbols, including the softkey labels.
    local shade=CreateElement'ceMeshPoly'
    shade.name=p..'CHART_SHADE';shade.parent_element=gate;shade.collimated=false
    shade.vertices={{-w,y0-h},{-w,y0+h},{w,y0+h},{w,y0-h}}
    shade.indices={0,1,2,0,2,3};shade.material=MakeMaterial(nil,{0,0,0,255})
    shade.additive_alpha=false;shade.change_opacity=true
    shade.h_clip_relation=h_clip_relations.COMPARE;shade.level=8
    shade.element_params={p..'MAP_SHADE'};shade.controllers={{'opacity_using_parameter',0}}
    Add(shade)
end
return M
