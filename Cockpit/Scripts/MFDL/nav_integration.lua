-- SPDX-License-Identifier: GPL-3.0-only
-- Candidate adapter for the EXISTING root NAV device (23), not another device.
-- state/ui/store services are those already owned by nav_device.lua.
return function(layout,Controller,state,ui,services,env)
    local names={'PILOT','COPILOT'};local controller
    local function read(side)
        local p='AH6LMFD_'..names[side]..'_'
        local page=env.get(p..'PAGE')
        return {page=({[0]='TGP',[1]='HSD',[2]='FLT'})[page],power=env.get(p..'POWER')==1,
            ready=env.get(p..'UNFOLDED')==1,dc=env.get('DC_Bus_Voltage')>18 and env.get('DC_Bus_Voltage')<math.huge,
            sensor=env.get(p..'TGP')==1 and env.get('AH6LTGP_INSTALLED')==1,
            hover=ui.heads[side].hover,navpage=ui:frame(side).PAGE_ID,hsiMode=state.direct and'DIRECT'or state.guidanceMode or'COURSE',
            locked=env.get('AH6LCAMERA_LOCK_STATE')==1,laser=env.get('AH6LCAMERA_LASER_STATE')}
    end
    local function targets(side)
        local points={};for i,point in ipairs(state.route)do
            if point.target then points[#points+1]={point=point,index=i}end
        end
        local head=controller.heads[side];local selected=1
        for i,row in ipairs(points)do if row.point==head.targetBrowse then selected=i;break end end
        head.targetBrowse=points[selected]and points[selected].point or nil
        return points,selected
    end
    local function action(side,kind)
        if kind=='MARK'then
            if not env.settled()then return false,'WAIT FOR ROUTE IMPORT'end
            local index,message=services.store()
            if index then controller.heads[side].targetBrowse=state.route[index]end
            return index~=nil,message
        end
        local points,selected=targets(side);local head=controller.heads[side]
        local shift=({TARGET_PREV=-1,TARGET_NEXT=1,TARGET_PREV_PAGE=-8,TARGET_NEXT_PAGE=8})[kind]
        if shift then
            selected=math.max(1,math.min(#points,selected+shift));head.targetBrowse=points[selected]and points[selected].point
            return true,#points==0 and'NO STORED TARGETS'or''
        elseif kind=='TARGET_SELECT'then
            if not points[selected]then return false,'NO STORED TARGETS'end
            -- Candidate workflow adds optional explicit index to this method;
            -- existing HSD callers retain their original browse semantics.
            ui:setTarget(side,points[selected].index)
            return true,string.format('TGT %03d SET / TGP NOT MOVED',points[selected].index)
        elseif kind=='TARGET_SLAVE'then
            local point=ui:target();if not point then return false,'SET TGT BEFORE SLAVE'end
            return services.slave(point,side)
        end
        return false,'ACTION UNAVAILABLE'
    end
    -- Both heads share one camera. Coalesce successive absolute positions
    -- against the last requested step until the next regular readback.
    local requestedStep
    local function cameraBrightness(value)
        local percent=env.get('AH6LCAMERA_BRIGHTNESS')
        if type(percent)~='number' or not (percent>=9.99 and percent<=90.01) then return end
        local current=requestedStep or math.floor(percent/5+.5)
        local target=math.min(18,math.floor(value*20+.5))
        local command=target>current and 3967 or 3966
        requestedStep=target
        for i=1,math.abs(target-current)do
            env.root(command,1);env.root(command,0)
        end
    end
    controller=Controller.new(layout,{read=read,root=env.root,nav=env.nav,action=action,
         cameraBrightness=cameraBrightness,
         heading=env.heading,home=env.home,
         input=env.input,
        cancel=function(side)
            if env.cancelHeading then env.cancelHeading(side)end
        end,
        system=function(side,key)if env.systems then env.systems:button(side,key)end end,
        navLabel=function(side,key)return ui:frame(side)[key]end})
    local adapter={controller=controller}
    function adapter:receive(command,value)
        if controller:receive(command,value)then self:update();return true end
        return false
    end
    function adapter:update(dt)
        if dt then requestedStep=nil end
        controller:update()
        for side,name in ipairs(names)do
            local head=controller.heads[side];local s=read(side);local p='AH6LMFDL_'..name..'_'
            if env.systems then env.systems:visible(side,head.menu,s.page=='FLT'and s.power and s.ready and s.dc)end
            env.set(p..'MENU',head.menu=='SETTINGS'and 1 or head.menu=='TARGETS'and 2 or 0)
            local target=head.mode==1 and .15 or 1
            local step=(dt or 0)*1.7
            head.adapt=head.adapt+math.max(-step,math.min(step,target-head.adapt))
            local symbols=head.sym^1.5
            local gain=head.adapt*head.brt
            local camera=s.page=='TGP'
            local brightness=gain*symbols
            env.set(p..'SYM_KNOB',head.sym)
            env.set(p..'SYM',brightness)
            env.set(p..'DIM',1-(camera and brightness or gain))
            env.set(p..'INK',symbols);env.set(p..'COLR',head.colour)
            env.set(p..'BRT',head.brt);env.set(p..'CONT',head.contrast)
            env.set(p..'HAZE',(1-head.contrast)*.55)
            env.set('AH6LNAV_'..name..'_MAP_SHADE',.32+.42*head.contrast)
            env.set(p..'PNL',s.power and head.pnl or 0);env.set(p..'MODE',head.mode/2)
            env.set(p..'NOTICE',env.wrap(head.notice,24,4))
            env.set(p..'DISPLAY_TITLE','DISPLAY SETUP')
            env.set(p..'DISPLAY_INFO',string.format('%s   %s\nSYM %03.0f%%   PNL %03.0f%%\nBRT %03.0f%%  CONT %03.0f%%',
                head.mode==1 and'NIGHT'or'DAY',({'STD','GREEN','AMBER','ICE','WHITE'})[head.colour+1],
                head.sym*100,head.pnl*100,head.brt*100,head.contrast*100))
            for key,label in pairs(controller:labels(side))do env.set(p..key,env.wrap(label,10,2))end
            local points,selected=targets(side);local start=math.floor((selected-1)/8)*8+1
            for row=1,8 do
                local target=points[start+row-1]
                env.set(p..'TARGET_ROW'..row,target and string.format('%s%03d %s',start+row-1==selected and'>'or' ',target.index,target.point.label)or'')
            end
        end
    end
    return adapter
end
