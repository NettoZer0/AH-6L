-- Shared aircraft data/reserve/laser settings; independent view on each head.
-- No fuel, engine or weapon controls. Native code write requires an explicit CODE field transfer.
local M={pages={MAIN=0,SYSTEMS=1,ENG=2,FUEL=3,WPN=4,LSR=5,SETTINGS=6,ELEC=7,XMSN=8},LOW_FUEL_LB=80}
local function finite(v)return type(v)=='number'and v==v and math.abs(v)<math.huge end
local function bound(v,a,b)return finite(v)and v>=a and v<=b end
local function reading(v,fmt)return finite(v)and string.format(fmt,v)or'---'end
local function hm(hours)
    if not bound(hours,0,99.99)then return'--:--'end
    local m=math.floor(hours*60+1e-7);return string.format('%02d:%02d',math.floor(m/60),m%60)
end
function M.validCode(v)
    if not finite(v)or v%1~=0 then return false end
    local s=tostring(v);return s:match('^1[1-7][1-8][1-8]$')~=nil
end
-- Constant-current-flow estimate of the EXISTING main/aux model, including
-- its overboard vent when transfer fills MAIN. This does not change the FM.
function M.fuelTimes(main,aft,flow,aux,reserve)
    if not bound(main,0,401.1)or not bound(aft,0,412.1)or not bound(flow,.01,2000)then return end
    if not aux then return main/flow,math.max(0,main-(reserve or 0))/flow,false end
    local transfer=197*2.20462262185
    local drain=aft/transfer
    if flow>transfer and main/(flow-transfer)<drain then return end -- insufficient feed: do not predict through starvation
    local fill=flow<transfer and math.max(0,401-main)/(transfer-flow)or math.huge
    local segments={{math.min(fill,drain),flow}}
    if fill<drain then segments[#segments+1]={drain-fill,transfer}end
    local remaining=math.min(401,main+(transfer-flow)*drain)
    segments[#segments+1]={remaining/flow,flow}
    local elapsed,quantity,untilReserve=0,main+aft,nil
    if quantity<=(reserve or 0)then untilReserve=0 end
    for _,segment in ipairs(segments)do
        local duration,rate=unpack(segment)
        if not untilReserve and quantity-rate*duration<=(reserve or 0)then untilReserve=elapsed+(quantity-(reserve or 0))/rate end
        quantity=quantity-rate*duration;elapsed=elapsed+duration
    end
    return elapsed,untilReserve or elapsed,fill<drain
end
function M.new(env)
    local s={heads={{menu='MAIN'},{menu='MAIN'}},reserveMode='LB',reserve=80,lastTime=nil,flow=nil}
    local get,set=env.get,env.set
    local scratch=assert(env.scratch)
    function s:visible(side,menu,available)
        local h=self.heads[side]
        if h.menu~=menu then h.notice=''end
        h.menu=menu;h.available=available
        set('AH6LSYS_'..(side==1 and'PILOT'or'COPILOT')..'_PAGE',M.pages[menu]or 0)
    end
    function s:edit(side,kind)
        local h=self.heads[side];if not h.available then return false end
        return scratch:apply(function(text,deleting)
            if kind=='CODE'then
                if deleting then return false,'LASER CODE CANNOT BE CLEARED'end
                local code=tonumber(text)
                if not text:match('^%d%d%d%d$')or not M.validCode(code)then return false,'INVALID LASER CODE'end
                if get('AH6LTGP_INSTALLED')~=1 or not M.validCode(get('AH6LCAMERA_LASER_CODE'))or not env.laser then
                    return false,'LASER UNAVAILABLE'
                end
                if not env.laser(code)then return false,'LASER CODE NOT SENT'end
                self.pendingCode=code;self.pendingTime=self.lastTime;h.notice='SETTING CODE'
            else
                local value=deleting and 0 or tonumber(text)
                if not deleting and(#text>7 or not(text:match('^%d+%.?%d*$')or text:match('^%.%d+$')))then return false,'INVALID RESERVE'end
                if not bound(value,0,kind=='LB'and 813 or 599)then return false,'INVALID RESERVE'end
                self.reserveMode=kind;self.reserve=value;h.notice=deleting and'RESERVE CLEARED / ZERO'or'RESERVE ACCEPTED'
            end
            return true
        end)
    end
    function s:button(side,key)
        local h=self.heads[side]
        if not h.available then return end
        if not(h.menu=='FUEL'and(key=='L1'or key=='L2')or h.menu=='LSR'and key=='L1')then scratch:cancelDelete()end
        if h.menu=='FUEL'and(key=='L1'or key=='L2')then self:edit(side,key=='L1'and'LB'or'MIN')
        elseif h.menu=='FUEL'and key=='L3'then self.reserveMode='LB';self.reserve=M.LOW_FUEL_LB;h.notice='RESERVE RESET / 80 LB'
        elseif h.menu=='LSR'and key=='L1'then
            self:edit(side,'CODE')
        end
    end
    function s:paste(text)
        return scratch:paste(text)
    end
    function s:key(key)
        return scratch:key(key)
    end
    function s:update(now)
        local live=bound(get('FM_PHYSICS_REVISION'),1,1000000)
        local function value(name,a,b)local v=get(name);if live and bound(v,a,b)then return v end end
        local main=value('MainFuelTank_lb',0,401.1);local aft=value('AftFuelTank_lb',0,412.1)
        local flow=value('DBG_FUEL_FLOW',0,2000)
        local dt=finite(now)and self.lastTime and now-self.lastTime or nil
        if not flow or not dt or dt<0 or dt>1 then self.flow=flow
        elseif dt>0 then self.flow=(self.flow or flow)+(flow-(self.flow or flow))*(1-math.exp(-dt/5))end
        self.lastTime=finite(now)and now or nil
        if not flow or flow<=.01 then self.flow=nil end
        local aux=env.draw and env.draw(152);local auxOpen=bound(aux,.999,1)
        -- A handle animation is not proof of native transfer. Observe a full
        -- second of AFT depletion near the modeled rate before counting it as
        -- usable fuel. Reset on missing data, time discontinuities or closure.
        if not(main and aft and finite(now)and auxOpen and aft>.001)
            or not dt or dt<0 or dt>1 then
            self.fuelSample=nil;self.transferObserved=false;self.ventObserved=false
        end
        if main and aft and finite(now)and auxOpen and aft>.001 then
            local sample=self.fuelSample
            if not sample then
                sample={time=now,main=main,aft=aft,burn=0,burnValid=true};self.fuelSample=sample
            elseif dt and dt>0 then
                if flow then sample.burn=sample.burn+flow*dt/3600 else sample.burnValid=false end
            end
            local elapsed=now-sample.time
            if elapsed>=1 then
                local loss=sample.aft-aft;local expected=197*2.20462262185*elapsed/3600
                self.transferObserved=loss>=expected*.5 and loss<=expected*1.5
                -- Only call it venting when MAIN is full and measured total
                -- loss exceeds engine burn. Future overflow remains solely
                -- part of the endurance calculation, not a current caution.
                local totalLoss=sample.main+sample.aft-main-aft
                self.ventObserved=self.transferObserved and main>=400.9 and sample.burnValid
                    and totalLoss>sample.burn+.01
                self.fuelSample={time=now,main=main,aft=aft,burn=0,burnValid=true}
            end
        end
        local transferring=auxOpen and self.transferObserved==true
        local total=main and aft and main+aft
        -- The aft tank is not directly engine-fed. Do not count it as usable
        -- endurance with AUX closed; overflow venting is not engine consumption.
        local usable=main and(transferring and total or main)
        local average=self.flow
        local reserveLB=self.reserveMode=='LB'and self.reserve or nil
        local endurance,toReserve
        if usable and average then endurance,toReserve=M.fuelTimes(main,aft,average,transferring,reserveLB)end
        if self.reserveMode=='MIN'then toReserve=endurance and math.max(0,endurance-self.reserve/60)end
        set('AH6LSYS_MAIN',reading(main,'MAIN %.1f LB'));set('AH6LSYS_AFT',reading(aft,'AFT %.1f LB'))
        set('AH6LSYS_TOTAL',reading(total,'TOTAL %.1f LB'));set('AH6LSYS_FLOW',reading(flow,'FLOW %.1f LB/H'))
        set('AH6LSYS_ENDUR','ENDUR EST '..hm(endurance));set('AH6LSYS_TO_RESERVE','TO RSV EST '..hm(toReserve))
        set('AH6LSYS_RESERVE',string.format('RSV %.1f %s',self.reserve,self.reserveMode=='LB'and'LB'or'MIN'))
        set('AH6LSYS_FUEL_BASIS',self.ventObserved and'AUX OPEN / FUEL VENT'
            or transferring and'MAIN + AFT / AUX OPEN'
            or auxOpen and(aft and aft<=.001 and'AUX OPEN / AFT EMPTY'or'MAIN ONLY / CHECK XFER')
            or bound(aux,-1,1)and'MAIN ONLY / AUX CLOSED'or'MAIN ONLY / AUX ----')
        local atReserve=reserveLB and usable and usable<=reserveLB or self.reserveMode=='MIN'and endurance and endurance<=self.reserve/60
        local lowFuel=main and main<=80
        set('AH6LSYS_FUEL_WARN',lowFuel and'LOW FUEL'or atReserve and'FUEL RESERVE'or'')
        -- One aircraft-wide annunciator drives both heads on EVERY page. Keep
        -- its dwell timer when the active set changes, unless the current
        -- message clears, so a chattering flag cannot starve other warnings.
        local alerts={}
        local oilP=value('ENG_OIL_PRESSURE_PSI',0,1000)
        local oilQualified=value('ENG_OIL_QUALIFIED',0,1)
        local oilLow=value('ENG_OIL_LOW',0,1)
        local oilOK=value('ENG_OIL_SCHEMA',1,1)==1 and value('ENG_OIL_VALID',1,1)==1 and oilP~=nil
            and(oilQualified==0 or oilQualified==1)and(oilLow==0 or oilLow==1)
            and(oilLow==0 or oilQualified==1)
        local oilT=value('ENG_OIL_SCHEMA',1,1)==1 and value('ENG_OIL_THERMAL_VALID',1,1)==1
            and value('ENG_OIL_TEMPERATURE_C',-80,250)or nil
        local xp=value('XMSN_OIL_PRESSURE_PSI',0,1000)
        local xt=value('XMSN_OIL_TEMPERATURE_C',-80,250)
        local tt=value('TAIL_OIL_TEMPERATURE_C',-80,250)
        local xl=value('XMSN_OIL_LOW',0,1);local xh=value('XMSN_OIL_HOT',0,1)
        local xOK=value('XMSN_OIL_SCHEMA',1,1)==1 and value('XMSN_OIL_VALID',1,1)==1
            and xp~=nil and xt~=nil and tt~=nil and(xl==0 or xl==1)and(xh==0 or xh==1)
        local electricSequence=get('ELEC_SAMPLE_SEQ')
        local model=get('ELEC_MODEL_SCHEMA')==1
        local ev={};local eOK=value('ELEC_SCHEMA',1,1)==1 and value('ELEC_VALID',1,1)==1
            and(not model or(finite(electricSequence)and electricSequence>0 and electricSequence%1==0))
        for _,row in ipairs({{'DC_Bus_Voltage',0,40},{'AC_115_Bus_Voltage',0,150},
            {'AC_26_Bus_Voltage',0,40},{'Radio_Bus_Voltage',0,40},{'ELEC_BATTERY_CHARGE_PCT',0,100},
            {'ELEC_GENERATOR_SELECTED',0,1},{'ELEC_GENERATOR_ONLINE',0,1},{'ELEC_BATTERY_CONNECTED',0,1},
            {'AH6L_DMG_BATTERY_AVAILABLE',0,1},{'ELEC_EXTERNAL_AVAILABLE',0,1},
            {'ELEC_EXTERNAL_CONNECTED',0,1},{'ELEC_INVERTER_SELECTED',0,1}})do
            local v=value(row[1],row[2],row[3]);ev[row[1]]=v
            if v==nil or(row[3]==1 and v~=0 and v~=1)then eOK=false end
        end
        if model and get('ELEC_SAMPLE_SEQ')~=electricSequence then eOK=false end
        local function eState(key,yes,no)return eOK and(ev[key]==1 and yes or no)or'---'end
        set('AH6LSYS_ELEC_GEN_SEL',eState('ELEC_GENERATOR_SELECTED','SELECTED','OFF'))
        set('AH6LSYS_ELEC_GEN_STATE',eState('ELEC_GENERATOR_ONLINE','SUPPLY','NO OUTPUT'))
        set('AH6LSYS_ELEC_BATT_CONN',eState('ELEC_BATTERY_CONNECTED','CONNECTED','ISOLATED'))
        set('AH6LSYS_ELEC_BATT_STATE',not eOK and'---'or ev.AH6L_DMG_BATTERY_AVAILABLE==0 and'FAILED'
            or ev.ELEC_BATTERY_CHARGE_PCT==0 and'EMPTY'or'AVAILABLE')
        set('AH6LSYS_ELEC_EXT_AVAIL',eState('ELEC_EXTERNAL_AVAILABLE','AVAILABLE','ABSENT'))
        set('AH6LSYS_ELEC_EXT_CONN',eState('ELEC_EXTERNAL_CONNECTED','CONNECTED','ISOLATED'))
        set('AH6LSYS_ELEC_INVERTER',eState('ELEC_INVERTER_SELECTED','INVERTER ON','INVERTER OFF'))
        for _,row in ipairs({{'DC','DC_Bus_Voltage','DC BUS %.1f V'},
            {'AC115','AC_115_Bus_Voltage','115 AC %.1f V'},{'AC26','AC_26_Bus_Voltage','26 AC %.1f V'},
            {'RADIO','Radio_Bus_Voltage','RADIO %.1f V'},
            {'CHARGE','ELEC_BATTERY_CHARGE_PCT','BATT EST %.0f %%'}})do
            set('AH6LSYS_ELEC_'..row[1],reading(eOK and ev[row[2]]or nil,row[3]))
        end
        set('AH6LSYS_ELEC_DATA',eOK and''or'ELECTRICAL DATA INVALID')
        -- Model currents have their own schema: an older FM must never turn
        -- missing handles (usually zero) into apparently valid zero amperages.
        local loads={};local loadOK=eOK and value('ELEC_LOAD_SCHEMA',1,1)==1 and value('ELEC_LOAD_VALID',1,1)==1
        for _,row in ipairs({{'ELEC_GENERATOR_VOLTAGE',0,40},{'ELEC_BATTERY_VOLTAGE',0,40},
            {'ELEC_EXTERNAL_VOLTAGE',0,40},{'ELEC_EST_GENERATOR_AMPS',0,400},
            {'ELEC_EST_BATTERY_AMPS',-200,600},{'ELEC_EST_EXTERNAL_AMPS',0,400},
            {'ELEC_EST_DC_AMPS',0,400},{'ELEC_EST_RADIO_AMPS',0,100},
            {'ELEC_EST_AC115_AMPS',0,10},{'ELEC_EST_AC26_AMPS',0,10}})do
            loads[row[1]]=value(row[1],row[2],row[3]);if loads[row[1]]==nil then loadOK=false end
        end
        if model and get('ELEC_SAMPLE_SEQ')~=electricSequence then loadOK=false end
        for _,row in ipairs({{'GEN','ELEC_GENERATOR_VOLTAGE','ELEC_EST_GENERATOR_AMPS'},
            {'BATT','ELEC_BATTERY_VOLTAGE','ELEC_EST_BATTERY_AMPS'},
            {'EXT','ELEC_EXTERNAL_VOLTAGE','ELEC_EST_EXTERNAL_AMPS'},
            {'DC','DC_Bus_Voltage','ELEC_EST_DC_AMPS'},
            {'RADIO','Radio_Bus_Voltage','ELEC_EST_RADIO_AMPS'},
            {'AC115','AC_115_Bus_Voltage','ELEC_EST_AC115_AMPS'},
            {'AC26','AC_26_Bus_Voltage','ELEC_EST_AC26_AMPS'}})do
            local volts=ev[row[2]]or(loadOK and loads[row[2]]or nil)
            local amps=loadOK and loads[row[3]]or nil
            if amps~=nil and math.abs(amps)<.05 then amps=0 end -- Do not display signed negative zero at idle.
            for _,cell in ipairs({{'V',eOK and volts or nil,'%.1f'},
                {'A',amps,row[1]=='BATT'and'%+.1f'or'%.1f'}})do
                local key='AH6LSYS_ELEC_'..row[1]..'_'..cell[1]
                set(key,reading(cell[2],cell[3])) -- Preserve existing textual consumers.
                -- Native-safe numeric formats avoid the '=' text-coercion marker.
                -- A separate validity gate prevents missing data becoming zero.
                set(key..'_NUM',finite(cell[2])and cell[2]or 0)
                set(key..'_VALID',finite(cell[2])and 1 or 0)
            end
        end
        set('AH6LSYS_ELEC_GEN_ROW',not eOK and'GEN ---'or ev.ELEC_GENERATOR_ONLINE==1 and'GEN ON'
            or ev.ELEC_GENERATOR_SELECTED==1 and'GEN ARM'or'GEN OFF')
        local batteryRow=not eOK and'BATT ---'or ev.AH6L_DMG_BATTERY_AVAILABLE==0 and'BATT FAIL'
            or ev.ELEC_BATTERY_CONNECTED==0 and'BATT ISO'or ev.ELEC_BATTERY_CHARGE_PCT==0 and'BATT EMPTY'
            or not loadOK and'BATT CONN'or loads.ELEC_EST_BATTERY_AMPS<-.05 and'BATT CHG'
            or loads.ELEC_EST_BATTERY_AMPS>.05 and'BATT DIS'or'BATT IDLE'
        set('AH6LSYS_ELEC_BATT_ROW',batteryRow)
        set('AH6LSYS_ELEC_EXT_ROW',not eOK and'EXT ---'or ev.ELEC_EXTERNAL_CONNECTED==1 and'EXT CONN'
            or ev.ELEC_EXTERNAL_AVAILABLE==1 and'EXT AVAIL'or'EXT ABSENT')
        set('AH6LSYS_ELEC_NOTE',not eOK and'ELECTRICAL DATA INVALID'or not loadOK and'CURRENT DATA N/A'
            or string.format('BATT %.0f%% EST',ev.ELEC_BATTERY_CHARGE_PCT))
        if live then
            -- Display-only thresholds: 98..105% is acceptable, including endpoints.
            -- Do not change the EFM's LIM_NR_* publications or the VIDS indications.
            local nr=value('EFM_NR_RPM',0,200)
            local rotorAlerts={LIM_NR_LOW=nr~=nil and nr<98,LIM_NR_HIGH=nr~=nil and nr>105}
            for _,row in ipairs({{'ENG_OUT_WARN','ENGINE OUT'},{'LIM_NR_LOW','LOW ROTOR RPM'},
                {'LIM_NR_HIGH','ROTOR RPM HIGH'},{'LIM_TOT_MAX','TOT LIMIT'},
                {'LIM_TORQUE_MAX','TORQUE LIMIT'},{'LIM_N1_HIGH','N1 LIMIT'}})do
                local active=rotorAlerts[row[1]]
                if active==nil then active=bound(get(row[1]),.5,math.huge)end
                if active then alerts[#alerts+1]=row[2]end
            end
            if not oilOK or oilT==nil then alerts[#alerts+1]='OIL DATA'
            elseif oilQualified==1 and oilLow==1 then alerts[#alerts+1]='ENG OIL PRESS'end
            if not xOK then alerts[#alerts+1]='XMSN OIL DATA'
            else
                if xl==1 then alerts[#alerts+1]='XMSN OIL PRESS'end
                if xh==1 then alerts[#alerts+1]='XMSN OIL TEMP'end
            end
            if not eOK then alerts[#alerts+1]='ELEC DATA'
            elseif ev.ELEC_GENERATOR_ONLINE==0 then alerts[#alerts+1]='GEN OUT'end
            if lowFuel then alerts[#alerts+1]='LOW FUEL'end
            if atReserve then alerts[#alerts+1]='FUEL RESERVE'end
        else alerts[1]='ENG DATA'end
        local index
        for i,message in ipairs(alerts)do if message==self.alertCurrent then index=i;break end end
        if not index then index=1;self.alertAt=finite(now)and now or nil end
        if finite(now)then
            if not self.alertAt or(self.alertTime and now<self.alertTime)then self.alertAt=now end
            local steps=math.floor(math.max(0,now-self.alertAt)+1e-7)
            if #alerts>0 and steps>0 then index=(index-1+steps)%#alerts+1;self.alertAt=self.alertAt+steps end
            self.alertTime=now
        end
        self.alertCurrent=alerts[index]
        set('AH6LSYS_ALERT',self.alertCurrent or'');set('AH6LSYS_ALERT_COUNT',#alerts)
        for _,row in ipairs({{'N1','DBG_N1','N1 %.1f %%',0,110},{'N2','EFM_N2_RPM','N2 %.1f %%',0,130},
            {'NR','EFM_NR_RPM','NR %.1f %%',0,130},{'TRQ','ENGINE_TRQ','Q %.1f PSI',0,200},
            {'TOT','ENGINE_TOT','TOT %.0f C',-100,1500}})do set('AH6LSYS_'..row[1],reading(value(row[2],row[4],row[5]),row[3]))end
        for _,key in ipairs({'NR','N2'})do
            local rpm=value('EFM_'..key..'_RPM',0,130)
            -- XMSN display-only advisory band, matching the MFD rotor alerts.
            -- Endpoints are normal; invalid/missing readouts remain white '---'.
            set('AH6LSYS_XMSN_'..key..'_CAUTION',rpm~=nil and(rpm<98 or rpm>105)and 1 or 0)
        end
        set('AH6LSYS_OIL_PRESS',reading(oilOK and oilP or nil,'OIL %.1f PSI'))
        set('AH6LSYS_OIL_TEMP',reading(live and oilT or nil,'OIL %.1f C'))
        set('AH6LSYS_XMSN_PRESS',reading(live and xOK and xp or nil,'XMSN %.1f PSI'))
        set('AH6LSYS_XMSN_TEMP',reading(live and xOK and xt or nil,'XMSN %.1f C'))
        set('AH6LSYS_TAIL_TEMP',reading(live and xOK and tt or nil,'TAIL %.1f C'))
        set('AH6LSYS_XMSN_LOW',xOK and xl==1 and'LOW OIL PRESS'or'')
        set('AH6LSYS_XMSN_HOT',xOK and xh==1 and'HIGH OIL TEMP'or'')
        set('AH6LSYS_XMSN_DATA',xOK and''or'TRANSMISSION DATA INVALID')
        local xq=value('XMSN_OIL_QUANTITY',0,1);local tq=value('TAIL_OIL_QUANTITY',0,1)
        set('AH6LSYS_XMSN_QTY',reading(xOK and xq and xq*100 or nil,'MAIN EST %.0f %%'))
        set('AH6LSYS_TAIL_QTY',reading(xOK and tq and tq*100 or nil,'TAIL EST %.0f %%'))
        local drive=value('XMSN_DRIVE_VALID',1,1)==1 and value('XMSN_DRIVE_STATE',0,3)or nil
        set('AH6LSYS_XMSN_DRIVE',xOK and({[0]='ROTOR STOPPED',[1]='COUPLED',[2]='FREEWHEEL',[3]='DISCONNECTED'})[drive]or'DRIVE DATA INVALID')
        local xChannels=value('XMSN_OIL_SCHEMA',1,1)==1 and value('XMSN_OIL_VALID',1,1)==1
        local quantitySequence=get('ENG_THERMAL_SEQ')
        local engineQ=finite(quantitySequence)and quantitySequence>0 and quantitySequence%1==0
            and get('ENG_THERMAL_SCHEMA')==1 and get('ENG_THERMAL_VALID')==1
            and value('ENG_THERMAL_OIL_QUANTITY',0,1)or nil
        if get('ENG_THERMAL_SEQ')~=quantitySequence then engineQ=nil end
        for _,row in ipairs({{'ENGINE_P',oilOK and oilP or nil},{'ENGINE_T',oilT},
            {'ENGINE_Q',engineQ and engineQ*100 or nil},
            {'MAIN_P',xChannels and xp or nil},{'MAIN_T',xChannels and xt or nil},
            {'TAIL_T',xChannels and tt or nil},
            {'MAIN_Q',xChannels and xq and xq*100 or nil},{'TAIL_Q',xChannels and tq and tq*100 or nil}})do
            local key='AH6LSYS_OIL_TABLE_'..row[1]
            set(key,reading(row[2],row[1]:sub(-1)=='Q'and'%.0f'or'%.1f'))
            -- Numeric formats remove visible '=' markers without weakening the
            -- legacy text safeguard or treating unavailable channels as zero.
            set(key..'_NUM',finite(row[2])and row[2]or 0)
            set(key..'_VALID',finite(row[2])and 1 or 0)
        end
        -- A model-state oil estimate is not a new physical quantity transducer.
        -- Tail pressure remains inapplicable, rather than fictitious zero PSI.
        set('AH6LSYS_OIL_TABLE_TAIL_P','N/A')
        set('AH6LSYS_OIL_TABLE_NOTE',not(oilOK and oilT~=nil and xOK)and'OIL DATA INVALID'
            or xl==1 and xh==1 and'LOW PRESS / HIGH TEMP'
            or xl==1 and'LOW MAIN OIL PRESSURE'or xh==1 and'HIGH MAIN OIL TEMP'
            or engineQ==nil and'ENGINE QTY DATA N/A'or'')
        local code=get('AH6LCAMERA_LASER_CODE');local codeOK=get('AH6LTGP_INSTALLED')==1 and M.validCode(code)
        set('AH6LSYS_LASER_CODE',codeOK and string.format('CODE %04d',code)or'CODE UNAVAILABLE')
        if self.pendingCode and codeOK and code==self.pendingCode and get('AH6LCAMERA_LASER_STATE')~=1 then
            for _,h in ipairs(self.heads)do if h.menu=='LSR'then h.notice='CODE SET / LASER OFF'end end
            self.pendingCode=nil
        elseif self.pendingCode and finite(now)and self.pendingTime and now-self.pendingTime>1 then
            for _,h in ipairs(self.heads)do if h.menu=='LSR'then h.notice='CODE NOT SET'end end
            self.pendingCode=nil
        end
        set('AH6LSYS_LASER_STATE',get('AH6LCAMERA_LASER_STATE')==1 and'LASER ON'or'LASER OFF / INHIBITED')
        local stamp=get('AH6LWPN_TIME')
        local fresh=get('AH6LWPN_READY')==1 and finite(now)and finite(stamp)and stamp>=0 and now-stamp>=0 and now-stamp<.5
        set('AH6LSYS_WPN_VALID',fresh and 1 or 0)
        set('AH6LSYS_WPN_COMMON',fresh and((get('AH6LWPN_POWER')==1 and'AMS PWR ON'or'AMS PWR OFF')..' / '..(get('AH6LWPN_MASTER')==1 and'MASTER ARM'or'MASTER SAFE'))or'WEAPON DATA UNAVAILABLE')
        set('AH6LSYS_WPN_SELECT',fresh and('SELECT '..(({[-1]='LEFT',[0]='BOTH',[1]='RIGHT'})[get('AH6LWPN_SELECTOR')]or'N/A'))or'SELECT N/A')
        for i,h in ipairs(self.heads)do
            local p='AH6LSYS_'..(i==1 and'PILOT'or'COPILOT')..'_'
            set(p..'ENTRY','');set(p..'EDIT',0);set(p..'EDIT_TITLE','')
            set(p..'NOTICE',h.notice or'')
        end
    end
    return s
end
return M
