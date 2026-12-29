-- Mock only the DCS database boundary; run the actual entry, pylons and stores display.
return function(db)
    local colours={'Blue','Green','Orange','Red','Violet','Yellow'}
    local white={mass=4.38,length=.412,caliber=70,color={1,1,1}}
    local presets={HYDRA_70_M156=white}
    for i,name in ipairs(colours)do
        presets['S_8TsM_'..name:upper()]={color={i/10,0,1}}
    end
    db.predefined_warhead=function(id)return assert(presets[id])end
    db.predefined_engine=function(id)
        assert(id=='Mk66')
        return {total_mass=6.2,length=1.06,induced_RPS=20,work_time=1.1}
    end
    db.predefined_fm=function(id)assert(id=='Hydra70');return {}end
    db.specialize_engine_parameters=function(motor)return motor end
    db.specialize_fm_parameters=function(_,spec)return spec end
    db.CAT_ROCKETS=3
    db.HYDRA_70_M156=148
    db.wsType_Weapon,db.wsType_NURS,db.wsType_Rocket,db.wsType_Container=4,7,33,32
    local rockets={}
    db.declare_weapon=function(r)
        assert(r.wsTypeOfWeapon[4]==db.WSTYPE_PLACEHOLDER)
        rockets[#rockets+1]=r
        r.wsTypeOfWeapon[4]=#rockets
    end
    return function(stations,declared,display)
        assert(#rockets==6 and white.color[1]==1 and white.color[2]==1)
        local stock='{4F977A2A-CD25-44df-90EF-164BFA2AE72F}'
        local whiteId='{AH6L_LAU68_M156_WHITE}'
        local pod=assert(declared[whiteId])
        assert(pod.displayName=='LAU-68 - 7 x Hydra 70 M156 SM - White')
        assert(pod.wsTypeOfWeapon[4]==db.HYDRA_70_M156 and pod.Count==7)
        assert(math.abs(pod.Weight-115.76)<1e-6)
        local inventory={[stock]='WHITE',[whiteId]='WHITE'}
        assert(not declared[stock])
        local seen={}
        for i,name in ipairs(colours)do
            local id='{AH6L_LAU68_M156_'..name:upper()..'}'
            local pod=assert(declared[id])
            local label=name=='Violet' and 'Magenta' or name
            assert(pod.category==db.CAT_ROCKETS and pod.displayName=='LAU-68 - 7 x Hydra 70 M156 SM - '..label)
            assert(pod.Count==7 and #pod.Elements==8 and math.abs(pod.Weight-115.76)<1e-6)
            for j=1,7 do assert(pod.Elements[j+1].connector_name=='tube_0'..j)end
            local r=assert(rockets[pod.wsTypeOfWeapon[4]])
            assert(not seen[r.name] and r.scheme=='nurs-marker' and r.warhead~=white)
            assert(r.displayName=='Hydra 70 M156 SM' and r.user_name==r.displayName)
            assert(r.warhead.color[1]==i/10 and r.warhead.mass==white.mass)
            seen[r.name]=true
            inventory[id]=label:upper()
        end
        local current,values=nil,{}
        local dev={get_station_info=function()return {CLSID=current,count=7,weapon={level2=7}}end}
        local update=display.new(dev,function(k,v)values[k]=v end,{rocket=7},{},function()return 'rocket'end)
        for id,colour in pairs(inventory)do
            for n,station in ipairs(stations)do
                local count,rules=0,0
                for _,item in ipairs(station.items)do
                    if item.CLSID==id then
                        assert((item.obsolete==true)==(id==stock))
                        count=count+1
                    end
                end
                for _,rule in ipairs(stations[4].items[1].forbidden)do
                    if rule.station==n and rule.loadout[1]==id then rules=rules+1 end
                end
                assert(count==((n==1 or n==6)and 1 or 0) and rules==count,id)
            end
            current=id
            update({selector=0,left={},right={}})
            assert(values.S1_TYPE=='SM '..colour and values.S4_TYPE==values.S1_TYPE)
        end
    end
end
