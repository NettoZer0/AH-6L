-- Private keypad event source only. Never dispatch to aircraft/ARGUS/weapons.
if not dofile(LockOn_Options.script_path..'scope.lua').allowed()then need_to_be_closed=true;return end
local base=LockOn_Options.script_path..'../Scripts/Modern/'
local keys=dofile(base..'mfk_keys.lua')
local installed=get_param_handle('AH6L_AVIONICS_KIT')
local names={}
for i,row in ipairs(keys)do names[i]=row.connector end
local picking=dofile(base..'installation.lua').picking(names)
local input=dofile(base..'mfk_input.lua').new(keys)
local dev=GetSelf()
local seq=get_param_handle('AH6LMFK_KEY_SEQ')
local key=get_param_handle('AH6LMFK_KEY')
local available=get_param_handle('AH6LMFK_AVAILABLE')
local voltage=dofile(LockOn_Options.script_path..'../Scripts/Systems/ElectricalPower.lua')('KEYPAD')
local slots={}
for i=1,16 do slots[i]={key=get_param_handle('AH6LMFK_Q'..i..'_KEY'),seq=get_param_handle('AH6LMFK_Q'..i..'_SEQ')}end
local counter=0
seq:set(0);key:set('');available:set(0)
for _,row in ipairs(keys)do dev:listen_command(row.press);dev:listen_command(row.release)end
make_default_activity(.02)
local function powered()
    local v=voltage:get()
    return installed:get()==1 and type(v)=='number'and v==v and v>18 and v<math.huge
end
function SetCommand(command,value)
    if installed:get()~=1 then return end
    local row,event=input:receive(command,value)
    if row and event=='press'and powered()then
        -- Bounded ring: reader detects overflow instead of silently losing input.
        counter=counter+1;local slot=slots[(counter-1)%16+1]
        -- Numeric-looking strings may be coerced by the native Lua binding.
        -- A tagged packet keeps digit keys textual across child contexts.
        local packet='KEY_'..row.id
        slot.key:set(packet);slot.seq:set(counter)
        key:set(packet);seq:set(counter)
    end
end
function update()
    picking(installed:get()==1)
    local on=powered();available:set(on and 1 or 0)
    if not on then input:reset()end
end
need_to_be_closed=false
