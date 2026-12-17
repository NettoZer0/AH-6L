-- Full replacement of flight symbology; bottom bezel remains owned by MFDL.
-- All text uses the common B612 font helper, including numeric quantities.
return function(prefix,parent)
    local path=LockOn_Options.script_path..'Modern/'
    local D=dofile(path..'drawing.lua')(prefix..'SYS_',dofile(path..'palette.lua'))
    local side=prefix:find('COPILOT',1,true)and'COPILOT'or'PILOT'
    local p='AH6LSYS_'..side..'_'
    local base=D.root('ROOT',parent,{prefix..'PAGE',p..'PAGE'},
        {{'parameter_in_range',0,1.9,2.1},{'parameter_in_range',1,.9,8.1}})
    D.rect('BG',base,-.1016,-.0762,.1016,.0762,'black',7,h_clip_relations.INCREASE_IF_LEVEL)
    local function gate(name,owner,param,a,b)return D.root(name,owner,{param},{{'parameter_in_range',0,a,b}})end
    local function text(name,owner,value,param,x,y,size,color,align,format)
        D.text(name,owner,value,param,x,y,size or .0060,color or'white',align or'CenterCenter',8,format)
    end
    local function panel(name,id,title)
        local g=gate(name,base,p..'PAGE',id-.1,id+.1)
        text(name..'_TITLE',g,title,nil,0,.058,.0078)
        D.line(name..'_RULE',g,{{-.065,.049},{.065,.049}},{0,1},'dim',.0004)
        return g
    end
    local menu=panel('MENU',1,'SYSTEMS')
    text('MENU_INFO',menu,'SELECT SYSTEM\nWITH SIDE KEY',nil,0,.006,.0065)
    local eng=panel('ENG',2,'ENGINE')
    for i,row in ipairs({{'N1','N2'},{'NR','TRQ'},{'TOT','OIL_PRESS'},{'OIL_TEMP'}})do
        for j,key in ipairs(row)do text('ENG_'..key,eng,nil,'AH6LSYS_'..key,j==1 and-.058 or .058,.035-(i-1)*.021,.0064,'white',j==1 and'LeftCenter'or'RightCenter')end
    end
    local elec=panel('ELEC',7,'ELECTRICAL')
    text('ELEC_HEADER_SYSTEM',elec,'SOURCE / BUS',nil,-.065,.039,.0048,'cyan','LeftCenter')
    text('ELEC_HEADER_V',elec,'V',nil,.012,.039,.0054,'cyan','RightCenter')
    text('ELEC_HEADER_A',elec,'A',nil,.065,.039,.0054,'cyan','RightCenter')
    for i,row in ipairs({{'GEN',.027},{'BATT',.016},{'EXT',.005},
        {'DC',-.009,'DC TOTAL'},{'RADIO',-.020,'RADIO'},{'AC115',-.031,'115 AC'},{'AC26',-.042,'26 AC'}})do
        local key,y,label=row[1],row[2],row[3]
        text('ELEC_'..key..'_ROW',elec,label,not label and('AH6LSYS_ELEC_'..key..'_ROW')or nil,-.065,y,.0052,'white','LeftCenter')
        for _,column in ipairs({{'V',.012,'%.1f'},{'A',.065,key=='BATT'and'%+.1f'or'%.1f'}})do
            local name='ELEC_'..key..'_'..column[1]
            local param='AH6LSYS_'..name
            local valid=gate(name..'_LIVE',elec,param..'_VALID',.5,1.5)
            local missing=gate(name..'_MISSING',elec,param..'_VALID',-.1,.1)
            text(name,valid,nil,param..'_NUM',column[2],y,.0062,'white','RightCenter',column[3])
            text(name..'_NA',missing,'---',nil,column[2],y,.0062,'white','RightCenter')
        end
    end
    D.line('ELEC_DIVIDER',elec,{{-.065,-.0015},{.065,-.0015}},{0,1},'dim',.00035)
    text('ELEC_NOTE',elec,nil,'AH6LSYS_ELEC_NOTE',0,-.051,.0040,'yellow')
    local xmsn=panel('XMSN',8,'TRANSMISSION')
    text('OIL_HEADER_CIRCUIT',xmsn,'CIRCUIT',nil,-.065,.037,.0048,'cyan','LeftCenter')
    for _,column in ipairs({{'P','PSI',0},{'T','TEMP C',.032},{'Q','QTY% EST',.065}})do
        text('OIL_HEADER_'..column[1],xmsn,column[2],nil,column[3],.037,.0043,'cyan','RightCenter')
    end
    for i,key in ipairs({'ENGINE','MAIN','TAIL'})do
        local y=.020-(i-1)*.018
        text('OIL_'..key..'_LABEL',xmsn,key,nil,-.065,y,.0055,'white','LeftCenter')
        for _,column in ipairs({{'P',0},{'T',.032},{'Q',.065}})do
            local name='OIL_'..key..'_'..column[1]
            if key=='TAIL'and column[1]=='P'then
                -- No tail pressure circuit/sensor: inapplicable, not missing/zero.
                text(name,xmsn,'N/A',nil,column[2],y,.0064,'white','RightCenter')
            else
                local param='AH6LSYS_OIL_TABLE_'..key..'_'..column[1]
                local valid=gate(name..'_LIVE',xmsn,param..'_VALID',.5,1.5)
                local missing=gate(name..'_MISSING',xmsn,param..'_VALID',-.1,.1)
                text(name,valid,nil,param..'_NUM',column[2],y,.0064,'white','RightCenter',column[1]=='Q'and'%.0f'or'%.1f')
                text(name..'_NA',missing,'---',nil,column[2],y,.0064,'white','RightCenter')
            end
        end
    end
    for _,row in ipairs({{'NR',-.065,'LeftCenter'},{'N2',.065,'RightCenter'}})do
        for flag=0,1 do
            local owner=gate('XMSN_'..row[1]..'_STATE'..flag,xmsn,
                'AH6LSYS_XMSN_'..row[1]..'_CAUTION',flag-.1,flag+.1)
            text('XMSN_'..row[1]..(flag==1 and'_CAUTION'or''),owner,nil,
                'AH6LSYS_'..row[1],row[2],-.033,.0064,flag==1 and'yellow'or'white',row[3])
        end
    end
    text('XMSN_DRIVE',xmsn,nil,'AH6LSYS_XMSN_DRIVE',0,-.044,.0058,'cyan')
    text('OIL_NOTE',xmsn,nil,'AH6LSYS_OIL_TABLE_NOTE',0,-.052,.0034,'yellow')
    local fuel=panel('FUEL',3,'FUEL')
    for i,key in ipairs({'MAIN','AFT','TOTAL','FLOW','ENDUR','TO_RESERVE','RESERVE'})do
        text('FUEL_'..key,fuel,nil,'AH6LSYS_'..key,.013,.037-(i-1)*.012,.0060)
    end
    text('FUEL_BASIS',fuel,nil,'AH6LSYS_FUEL_BASIS',0,-.049,.0048,'cyan')
    local wpn=panel('WPN',4,'WEAPONS')
    text('WPN_COMMON',wpn,nil,'AH6LSYS_WPN_COMMON',0,.040,.0048)
    text('WPN_SELECT',wpn,nil,'AH6LSYS_WPN_SELECT',0,.031,.0056)
    local live=gate('WPN_LIVE',wpn,'AH6LSYS_WPN_VALID',.5,1.5)
    D.line('PLANK',live,{{-.067,.016},{-.018,.006},{0,.014},{.018,.006},{.067,.016}},
        {0,1,1,2,2,3,3,4},'white',.0007)
    for i,x in ipairs({-.052,-.0175,.0175,.052})do
        local key='AH6LWPN_S'..i..'_';local y=(i==1 or i==4)and .007 or-.003
        text('STATION'..i,live,({'1','2','5','6'})[i],nil,x,y+.016,.0048,'cyan')
        text('TYPE'..i,live,nil,key..'TYPE',x,y,.0052)
        local box=gate('ACTIVE'..i,live,key..'ACTIVE',.5,1.5)
        D.line('BOX'..i,box,{{x-.0165,y-.004},{x+.0165,y-.004},{x+.0165,y+.004},{x-.0165,y+.004}},
            {0,1,1,2,2,3,3,0},'white',.0010)
        local valid=gate('COUNT_VALID'..i,live,key..'VALID',.5,1.5)
        local missing=gate('COUNT_MISSING'..i,live,key..'VALID',-.1,.1)
        text('COUNT'..i,valid,nil,key..'COUNT',x,y-.011,.0065,'yellow',nil,'%.0f')
        text('COUNT_NA'..i,missing,'N/A',nil,x,y-.011,.0065,'yellow')
    end
    text('WPN_MODE',live,nil,'AH6LWPN_MODE',0,-.030,.0054,'cyan')
    text('WPN_LEFT',live,nil,'AH6LWPN_SIDE1',-.002,-.042,.0048,'white','RightCenter')
    text('WPN_RIGHT',live,nil,'AH6LWPN_SIDE2',.002,-.042,.0048,'white','LeftCenter')
    local lsr=panel('LSR',5,'LASER SETUP')
    text('LSR_CODE',lsr,nil,'AH6LSYS_LASER_CODE',0,.025,.0090)
    text('LSR_STATE',lsr,nil,'AH6LSYS_LASER_STATE',0,.007,.0058)
    -- DISPLAY's existing controls/values are drawn by the common presentation.
    panel('DISPLAY',6,'DISPLAY')
    -- Field entry/messages use the common scratchpad footer; no modal editor.
end
