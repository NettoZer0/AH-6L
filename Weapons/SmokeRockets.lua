-- Fictional AH-6L marker colours. Keep the original white LAU-68 and its
-- CLSID intact for existing missions. Only the marker cloud changes colour.
local pods = {}
local group = _("Hydra 70 M156 SM")
local model = "hydra_m156"

local function markerType(key)
    local stock = predefined_warhead("HYDRA_70_M156")
    local motor = specialize_engine_parameters(predefined_engine("Mk66"), {})
    local mass = motor.total_mass + stock.mass
    if key == "WHITE" then
        -- Only the launcher label is local. Fire the stock DCS M156.
        return {wsType_Weapon, wsType_NURS, wsType_Rocket, HYDRA_70_M156}, mass
    end
    local name = "AH6L_M156_" .. key

    -- DCS may share its presets. Never recolour the stock white marker.
    local markerHead = {}
    for k,v in pairs(stock) do markerHead[k] = v end
    local rgb = predefined_warhead("S_8TsM_" .. key).color
    markerHead.color = {rgb[1], rgb[2], rgb[3]}

    local length = motor.length + markerHead.length
    local rocket = {
        category = CAT_ROCKETS, name = name, model = model,
        -- The editor groups launchers by weapon display name, not CLSID.
        user_name = group, displayName = group, display_name_short = "M156",
        class_name = "wAmmunitionNURS", scheme = "nurs-marker",
        wsTypeOfWeapon = {wsType_Weapon, wsType_NURS, wsType_Rocket, WSTYPE_PLACEHOLDER},
        shape_table_data = {{name=name, file=model, username=group, index=WSTYPE_PLACEHOLDER}},
        warhead = markerHead, engine = motor,
        fm = specialize_fm_parameters(predefined_fm("Hydra70"), {
            shapeName = model, mass = mass, L = length, I = mass*length^2/12,
            caliber = markerHead.caliber/1000, freq = motor.induced_RPS,
            wind_time = motor.work_time,
        }),
        properties = {dist_min=500, dist_max=4000},
    }
    declare_weapon(rocket)
    return rocket.wsTypeOfWeapon, mass
end

for index,colour in ipairs({"Blue", "Green", "Orange", "Red", "Magenta", "Yellow", "White"}) do
    -- Keep the DCS preset and existing mission identifiers for Magenta.
    local key = colour == "Magenta" and "VIOLET" or colour:upper()
    local clsid = "{AH6L_LAU68_M156_" .. key .. "}"
    local weaponType, mass = markerType(key)
    local elements = {{ShapeName="LAU-68", IsAdapter=true}}
    for i=1,7 do
        elements[i+1] = {ShapeName=model, connector_name=("tube_%02d"):format(i)}
    end
    local empty = 41.7
    declare_loadout({
        category = CAT_ROCKETS, CLSID = clsid,
        displayName = "LAU-68 - 7 x " .. group .. " - " .. _(colour),
        Picture = "LAU68.png", Count = 7, Elements = elements,
        attribute = {wsType_Weapon, wsType_NURS, wsType_Container, WSTYPE_PLACEHOLDER},
        wsTypeOfWeapon = weaponType,
        Weight_Empty = empty, Weight = empty + 7*mass, Cx_pil = 0.00146484375,
    })
    pods[index] = clsid
end

return pods
