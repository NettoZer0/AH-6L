-- Exercise the actual mission timer and F10 handlers with two clients.
local source = ... or io.read('*a')
local now, tick, restart, errors = 2, nil, {}, {}
local function noop() end
local function vector(x, y, z) return {x=x, y=y, z=z} end
local velocity = vector(0, 0, 0)
local ship = {
    isExist = function() return true end,
    getVelocity = function() return velocity end,
    getPosition = function()
        return {p=velocity, x=vector(1,0,0), y=vector(0,1,0), z=vector(0,0,1)}
    end,
}
local units = {['Naval-4-0']=ship}
local players = {}
for id, name in ipairs({'Alice', 'Bob'}) do
    local u = {
        getName = function() return name end,
        getPlayerName = function() return name end,
        getID = function() return id end,
        getGroup = function(self) return self end,
        isExist = ship.isExist, getVelocity = ship.getVelocity,
        getPoint = function(self) return self.point end,
        inAir = function(self) return self.air end,
        point = vector(0, 20, 0), air = false,
    }
    players[id], units[name] = u, u
end
local host = {
    type=type, tostring=tostring, pairs=pairs, ipairs=ipairs, pcall=pcall,
    math=math, table=table, string=string,
    Unit = {getByName = function(name) return units[name] end},
    coalition = {getPlayers = function(side) return side == 2 and players or {} end},
    trigger = {action={outText=noop, outTextForGroup=noop, smoke=noop}, smokeColor={}},
    world = {addEventHandler=noop},
    env = {error=function(err) errors[#errors+1] = err end},
    timer = {getTime=function() return now end, scheduleFunction=function(fn) tick=fn end},
    missionCommands = {
        addSubMenuForGroup=noop,
        addCommandForGroup=function(id, label, menu, fn)
            if label:find('Restart my run') then restart[id] = fn end
        end,
    },
}
host._G = host
if setfenv then
    setfenv(assert(loadstring(source, '@AH6L_ShipHopping.lua')), host)()
else
    assert(load(source, '@AH6L_ShipHopping.lua', 't', host))()
end
local function advance(ticks)
    for i=1,ticks do
        now = tick(nil, now)
        assert(not errors[1], errors[1])
    end
end
advance(1)
local run = host.SHIPHOPPING
assert(run.players.Alice.welcome and run.players.Bob.welcome)
restart[1]() -- Before the three-second welcome delay expires.
advance(1)
assert(run.players.Alice.target == run.config.pads[1] and run.players.Bob.welcome)
advance(16)
assert(run.players.Bob.target == run.config.pads[1])
for _,u in ipairs(players) do u.air = true end
advance(13)
local pad = run.config.pads[1]
for _,u in ipairs(players) do u.air = false; u.point = vector(pad.x, 8, pad.z) end
advance(23)
assert(run.pilots.Alice.points == 300 and run.pilots.Bob.points == 300)
restart[1]() -- Cancel only Alice's pending transition to the next ship.
advance(42)
assert(run.pilots.Alice.points == 0 and run.players.Alice.target == run.config.pads[1])
assert(run.pilots.Bob.points == 300 and run.players.Bob.target == run.config.pads[2])
