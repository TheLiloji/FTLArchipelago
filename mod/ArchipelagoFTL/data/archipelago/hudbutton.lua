local TAG = "[AP-button] "

-- A button in the top right corner of a run opens the dashboard, like TAB. It is one of FTL's top bar buttons:
-- the empty box is cut from the game's wrench button (light, yellow under the mouse, as the game draws it, and
-- Multiverse's own when it redraws them), with the logo of Trapper444's button on it. Without the game's
-- pictures (a mod that redraws them at another size), Trapper444's whole button is drawn instead.
local BOX = "statusUI/top_optionswrench_on.png"
local BOX_HOVER = "statusUI/top_optionswrench_select2.png"
local ICON = "ap_button_icon.png"
local IMAGE = "ap_button.png"
local IMAGE_HOVER = "ap_button_hover.png"
-- The game's pictures are 55x55 with their glow; the box itself starts 8 pixels in and is 41 wide. Laid at the
-- height of the JUMP, ship and wrench buttons.
local PICTURE = { x = 1280 - 55 - 6, y = 22, w = 55, h = 55 }
local AREA = { x = PICTURE.x + 8, y = PICTURE.y + 7, w = 41, h = 41 }
-- Cut so the wrench is left out: the corners and edges come from the rim, the middle from a plain patch.
local CAPS = { 14, 14, 14, 14 }
local PLAIN = { x = 20, y = 20, w = 2, h = 2 }

local textures = {}
local hovering = false

local function texture(name)
    if textures[name] == nil then
        local ok, id = pcall(function() return Hyperspace.Resources:GetImageId(name) end)
        textures[name] = (ok and id) or false
    end
    return textures[name] or nil
end

local function gameBox(name)
    local id = texture(name)
    if id and id.width == 55 and id.height == 55 then return id end
    return nil
end

local function inRun()
    local ok, yes = pcall(function()
        return Hyperspace.App.world.bStartedGame == true and Hyperspace.App.menu.bOpen ~= true
    end)
    return ok and yes
end

-- FTL dims its own top bar buttons under its windows (pause menu, event, map, ship and store screens): the button is
-- drawn after the whole interface, so it would stay lit on top of them and open the TAB from there. Hyperspace does
-- not expose the ship and store windows themselves, only their drawing: a tabbed window drawn this frame or the one
-- before (a click comes between two frames) means one is open.
local frame = 0
local tabbedFrame = -10

if Defines.RenderEvents.TABBED_WINDOW ~= nil then
    script.on_render_event(Defines.RenderEvents.TABBED_WINDOW, function() end, function()
        tabbedFrame = frame
    end)
end

local function underGameWindow()
    if tabbedFrame >= frame - 1 then
        return true
    end
    local open = false
    local function seen(read)
        local ok, yes = pcall(read)
        if ok and yes == true then open = true end
    end
    seen(function() local gui = Hyperspace.App.gui return gui.menu_pause or gui.event_pause or gui.choiceBoxOpen end)
    seen(function() return Hyperspace.App.world.starMap.bOpen end)
    return open
end

local function inside(x, y)
    return x >= AREA.x and x < AREA.x + AREA.w and y >= AREA.y and y < AREA.y + AREA.h
end

function apHudButtonArea()
    return AREA
end

function apHudButtonResetForTesting()
    textures = {}
end

local function draw()
    if not inRun() or (_G.apDashboardOpen and apDashboardOpen()) or underGameWindow() then
        hovering = false
        return
    end
    local mx, my = apMousePosition(-1, -1)
    hovering = inside(mx, my)
    local box, icon = gameBox(hovering and BOX_HOVER or BOX), texture(ICON)
    if box and icon then
        apUi.slice(box, { x = 0, y = 0, w = 55, h = 55 }, CAPS, PICTURE.x, PICTURE.y, PICTURE.w, PICTURE.h,
            { centre = PLAIN, run = PLAIN })
        local iw, ih = icon.width or 25, icon.height or 26
        Graphics.CSurface.GL_BlitImage(icon, AREA.x + math.floor((AREA.w - iw) / 2),
            AREA.y + math.floor((AREA.h - ih) / 2), iw, ih, 0, Graphics.GL_Color(1, 1, 1, 1), false)
    else
        local id = texture(hovering and IMAGE_HOVER or IMAGE)
        if id then
            Graphics.CSurface.GL_BlitImage(id, AREA.x - 4, AREA.y - 4, AREA.w + 8, AREA.h + 10, 0,
                Graphics.GL_Color(1, 1, 1, 1), false)
        end
    end
    if hovering then
        Hyperspace.Mouse.tooltip = apT("button.dashboard")
    end
end

script.on_render_event(Defines.RenderEvents.GUI_CONTAINER, function() end, function()
    pcall(draw)
    frame = frame + 1
end)

script.on_internal_event(Defines.InternalEvents.ON_MOUSE_L_BUTTON_DOWN, function(x, y)
    if not inRun() or (_G.apDashboardOpen and apDashboardOpen()) or underGameWindow() then
        return Defines.Chain.CONTINUE
    end
    x, y = apMousePosition(x, y)
    if not inside(x, y) then
        return Defines.Chain.CONTINUE
    end
    apToggleHud()
    log(TAG .. "dashboard opened by the button")
    return Defines.Chain.PREEMPT
end)

log(TAG .. "dashboard button loaded")
