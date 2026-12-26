-- Input/idle-stop controller only. Uses existing throttle/cutoff device commands;
-- no engine calibration, native command IDs or per-frame hardware polling.
return function(dev, commands, idlePercent)
    local function finite(value)
        return type(value)=='number' and value==value and value~=math.huge and value~=-math.huge
    end
    local function clamp(value, low, high) return math.max(low, math.min(high, value)) end
    if type(idlePercent)=='string' then idlePercent=tonumber((idlePercent:gsub(',', '.'))) end
    if not finite(idlePercent) or idlePercent<1 or idlePercent>90 then idlePercent=37.5 end
    local idle=idlePercent/100
    local released, applying=false, false
    local held=false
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
    local function remember(value)
        -- Re-engage only after advancing FROM the cutoff section TO idle.
        -- Replaying an above-idle sample after an explicit release must not
        -- immediately cancel that release or block the downward crossing.
        if not held and throttle<0 and value>=0 then stop(false) end
        throttle=value
    end
    local function apply(value)
        value=bounded(value)
        remember(value)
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
        released, applying=cold==true, false
        held=false
        throttle, lastAxis=cold and -1 or 1, nil
        -- Initialization owns its existing clickable writes; do not dispatch
        -- controls or replay a previous mission's axis here.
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
        -- Optional momentary release alongside the existing End/mouse toggle.
        -- Repeated or malformed events must not move controls or spam feedback.
        if not finite(value) or (value~=0 and value~=1) then return end
        local pressed=value==1
        if pressed==held then return end
        held=pressed
        -- Never close through a below-idle lever or force it back up to idle.
        -- After release below idle, the ordinary upward crossing re-locks it.
        stop(held or throttle<0)
        refreshAxis()
        return held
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
            remember(allowed)
        end
    end
    return control
end
