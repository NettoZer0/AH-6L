-- Aircraft exporter with mocked SRS helpers and DCS devices. No live voice client.
local root = AH6L_TEST_ROOT or './'
local schema = dofile(root..'Cockpit/Scripts/Radios/Stock/bridge_schema.lua')
local a = schema.args
local args = {
    [a.schema]=schema.version, [a.heartbeat]=.5, [a.ready]=1, [a.selected]=.5,
    [a.ptt]=1, [a.owner]=.5, [a.release_required]=0, [a.master]=.8,
    [a.monitor1]=1, [a.monitor2]=.5, [a.monitor3]=1,
    [85]=.5, [95]=.75, [106]=1
}
local panel = {get_argument_value=function(_,n) return args[n] end}
local function radio(hz, modulation)
    return {
        hz=hz, on=true, is_on=function(self) return self.on end,
        get_frequency=function(self) return self.hz end,
        get_modulation=function() return modulation end
    }
end
local devices = {[0]=panel, [17]=radio(124.8e6,0), [18]=radio(251e6,0), [24]=radio(40e6,1)}
local now = 30.1
local api = {
    GetDevice=function(id) return devices[id] end,
    LoGetModelTime=function() return now end
}
local function loadExporter(env)
    env._G = env
    setmetatable(env,{__index=_G})
    local module = setfenv(assert(loadfile(root..'SRS/autoload.lua')),env)()
    local sr = {
        exporters={},
        getRadioModulation=function(id) return devices[id]:get_modulation() end,
        getRadioFrequency=function(id) return devices[id]:get_frequency() end
    }
    module.register(sr)
    local export = assert(sr.exporters['AH-6L'])
    return function(data)
        return export(data or {unit='AH-6L',unitId=42,radios={}},sr)
    end
end

local function check(data)
    assert(data.radios[1].freq==100 and data.selected==2, 'SRS did not read the cockpit panel')
    for i,id in ipairs({17,18,24}) do
        local r = data.radios[i+1]
        assert(r.freq==devices[id].hz and r.modulation==devices[id]:get_modulation(), 'Radio '..id)
        assert(math.abs(r.volume-({.4,.3,.8})[i])<1e-6)
    end
    assert(not data.capabilities.dcsPtt and not data.ptt and not data.intercomHotMic)
end

-- GameGUI has an Export table. Older Export.lua hosts supply globals instead.
local export = loadExporter({Export=api})
local data = export()
check(data)
check(loadExporter({GetDevice=api.GetDevice, LoGetModelTime=api.LoGetModelTime})())

-- Reuse an update to detect stale channels. One radio fault must stay local.
devices[17].hz = 110e6
devices[18].on = false
devices[24].get_commanded_frequency = devices[24].get_frequency
devices[24].get_frequency = nil
args[a.heartbeat] = .51
now = 30.7
export(data)
assert(data.radios[2].rxOnly and data.radios[3].freq==1 and data.radios[3].volume==0)
assert(data.radios[4].freq==40e6 and not data.ptt)
devices[17].get_frequency = function() error('device unavailable') end
export(data)
assert(data.radios[2].freq==1 and not data.radios[2].rxOnly and data.radios[4].freq==40e6)

local function silent()
    export(data)
    assert(data.selected==-1 and not data.ptt)
    for _,r in ipairs(data.radios) do assert(r.freq==1 and r.volume==0) end
end
args[a.ready]=0
silent()
args[a.ready]=1
now=34
silent()
now=30.7
api.GetDevice=nil
silent()
print('PASS: AH-6L SRS GameGUI and legacy export, selection, radio isolation and stale data (mock devices)')
