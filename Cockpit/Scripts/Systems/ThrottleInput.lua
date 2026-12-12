-- Input/idle-stop controller only. Uses existing throttle/cutoff device commands;
-- no engine calibration, native command IDs or per-frame hardware polling.
return function(dev, commands, idlePercent)
    local function finite(value)
        return type(value)=='number' and value==value and value~=math.huge and value~=-math.huge
    end
    local function clamp(value, low, high) return math.max(low, math.min(high, value)) end
    if type(idlePercent)=='string' then idlePercent=tonumber((idlePercent:gsub(',', '.'))) end
    if not finite(idlePercent) or idlePercent<1 or idlePercent>90 then idlePercent=15 end
    local idle=idlePercent/100
    local held, released, applying=false, false, false
    local throttle, lastAxis=0, nil
    local control={}

    local function write(command, value)
        -- Clickable callbacks can re-enter the helper. Our own writes must not
        -- be mistaken for a new manual input or recursively process the axis.
        applying=true
        dev:performClickableAction(command, value)
        dispatch_action(nil, command, value)
        applying=false
    end
    local function stop(open, force)
        if open~=released or force then
            released=open
            write(commands.throttleIdleCutoff, open and 1 or 0)
        end
    end
    local function bounded(value)
        value=clamp(value, -1, 1)
        if math.abs(value)<1e-9 then value=0 end -- numerical detent, not a deadzone
        if value<0 and not (released or held) then value=0 end
        return value
    end
    local function apply(value)
        value=bounded(value)
        if value>0 and not held then stop(false) end
        throttle=value
        write(commands.throttle, value)
    end
    local function refreshAxis()
        if lastAxis==nil then return end
        local position=(1-lastAxis)/2 -- physical travel: closed=0, full open=1
        local value
        if position<idle then value=position/idle-1
        else value=(position-idle)/(1-idle) end
        apply(value)
    end

    function control.reset(cold)
        held, released, applying=false, cold==true, false
        throttle, lastAxis=cold and -1 or 1, nil
        -- Initialization owns its existing clickable writes; do not dispatch
        -- controls or replay a previous mission's axis/button here.
    end
    function control.axis(value)
        if not finite(value) then return end
        lastAxis=clamp(value, -1, 1)
        refreshAxis()
    end
    function control.legacyAxis(value)
        if not finite(value) then return end
        lastAxis=nil
        -- Preserve the original Throttle binding's exact idle-to-full mapping.
        apply(clamp((1-value)/2, 0, 1))
    end
    function control.manual(value)
        if not finite(value) then return end
        lastAxis=nil
        apply(value)
    end
    function control.toggleStop()
        local open=not released
        if held or throttle<0 then open=true end
        stop(open)
        refreshAxis()
    end
    function control.hold(value)
        local pressed=finite(value) and value>.5
        if pressed==held then return end
        held=pressed
        if held then stop(true)
        elseif throttle>=0 then stop(false) end
        -- A stationary hardware axis must respond to releasing the stop;
        -- never replay it after mouse/keyboard/legacy-axis input takes over.
        refreshAxis()
    end
    function control.observeStop(value)
        if applying or not finite(value) then return end
        local requested=value>.5
        local open=requested or held or throttle<0
        released=open
        if open~=requested then stop(open, true) end
        refreshAxis()
    end
    function control.observeThrottle(value)
        if applying or not finite(value) then return end
        lastAxis=nil
        local allowed=bounded(value)
        if allowed~=value then apply(allowed)
        else
            throttle=allowed
            if throttle>0 and not held then stop(false) end
        end
    end
    return control
end
