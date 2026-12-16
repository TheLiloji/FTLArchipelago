local ui = {}

ui.COLOR = {
    shade = { 0.0, 0.0, 0.0, 0.72 },
    window = { 0.07, 0.075, 0.10, 0.97 },
    card = { 0.12, 0.125, 0.17, 0.96 },
    hover = { 0.17, 0.165, 0.24, 1.0 },
    faint = { 0.22, 0.23, 0.30, 1.0 },
    border = { 0.59, 0.55, 0.86, 1.0 },
    accent = { 0.36, 0.32, 0.62, 1.0 },
    title = { 0.78, 0.74, 0.96, 1.0 },
    text = { 0.90, 0.93, 0.88, 1.0 },
    dim = { 0.55, 0.57, 0.62, 1.0 },
    good = { 0.55, 0.82, 0.55, 1.0 },
    warn = { 0.88, 0.74, 0.42, 1.0 },
    bad = { 0.88, 0.45, 0.42, 1.0 },
    useful = { 0.52, 0.68, 0.96, 1.0 },
    -- The dashboard's skin: outline of its panels, labels above a value, text on its CLOSE button.
    panel_edge = { 0.36, 0.32, 0.62, 1.0 },
    label = { 0.78, 0.74, 0.96, 1.0 },
    tab_text = { 0.55, 0.51, 0.78, 1.0 },
    close_ink = { 0.11, 0.09, 0.18, 1.0 },
    -- The outline of the selected panel (a category in Checks).
    select = { 1.0, 1.0, 1.0, 1.0 },
}

-- A theme's colours, used instead of the ones above while a themed window draws (nil: none).
ui.override = nil

function ui.color(name, alpha)
    local c = (ui.override and ui.override[name]) or ui.COLOR[name] or ui.COLOR.text
    return Graphics.GL_Color(c[1], c[2], c[3], alpha or c[4])
end

function ui.rect(x, y, w, h, tone, alpha)
    Graphics.CSurface.GL_DrawRect(x, y, w, h, ui.color(tone, alpha))
end

function ui.outline(x, y, w, h, tone, thickness)
    Graphics.CSurface.GL_DrawRectOutline(x, y, w, h, ui.color(tone), thickness or 1)
end

-- Multiverse ships its own fonts 5, 10 and 13, without the letters English does not use (ß ü í á ò ã...). Font 0
-- has them but is bigger, with lines that overlap: layouts made for font 10 broke. So under Multiverse, outside
-- English, 5 is written in 6 and 13 in 12 (same sizes, every letter), and font 10, which has no twin, writes its
-- accented letters plain (é as e, ü as ue, ß as ss): the text keeps the size every layout was made for.
local TWIN_FONTS = { [5] = 6, [13] = 12 }
local PLAIN = {
    ["à"] = "a", ["â"] = "a", ["á"] = "a", ["ã"] = "a", ["ä"] = "ae", ["ç"] = "c", ["é"] = "e", ["è"] = "e",
    ["ê"] = "e", ["ë"] = "e", ["í"] = "i", ["ì"] = "i", ["î"] = "i", ["ï"] = "i", ["ñ"] = "n", ["ó"] = "o",
    ["ò"] = "o", ["ô"] = "o", ["õ"] = "o", ["ö"] = "oe", ["ú"] = "u", ["ù"] = "u", ["û"] = "u", ["ü"] = "ue",
    ["ß"] = "ss", ["À"] = "A", ["Â"] = "A", ["Á"] = "A", ["Ã"] = "A", ["Ä"] = "Ae", ["Ç"] = "C", ["É"] = "E",
    ["È"] = "E", ["Ê"] = "E", ["Ë"] = "E", ["Í"] = "I", ["Î"] = "I", ["Ñ"] = "N", ["Ó"] = "O", ["Ô"] = "O",
    ["Õ"] = "O", ["Ö"] = "Oe", ["Ú"] = "U", ["Ù"] = "U", ["Û"] = "U", ["Ü"] = "Ue", ["¿"] = "", ["¡"] = "",
    ["º"] = "o", ["ª"] = "a", ["œ"] = "oe", ["Œ"] = "OE",
}
local function multiverse()
    return _G.apGameName == "FTL Multiverse"
end
local function english()
    return not _G.apLangCode or (apLangCode() or "en") == "en"
end

function ui.font(font, value)
    if TWIN_FONTS[font] and multiverse() and (not english() or tostring(value):find("[\128-\255]")) then
        return TWIN_FONTS[font]
    end
    return font
end

-- The text as the font can write it: under Multiverse, font 10 loses its accents rather than letters.
function ui.glyphs(font, value)
    value = tostring(value)
    if font == 10 and multiverse() and value:find("[\128-\255]") then
        return (value:gsub("[\194-\197][\128-\191]", function(letter) return PLAIN[letter] end))
    end
    return value
end

function ui.width(font, value)
    return Graphics.freetype.easy_measureWidth(ui.font(font, value), ui.glyphs(font, value))
end

-- How many lines a text takes once wrapped to a width. FTL gives the wrapped text's size: its height over the height
-- of one line. Without it, the width over the room, which can be one line short.
function ui.lineCount(font, w, value)
    value = ui.glyphs(font, value)
    font = ui.font(font, value)
    local ok, lines = pcall(function()
        local measure = Graphics.freetype.easy_measurePrintLines
        local all, one = measure(font, 0, 0, w, tostring(value)), measure(font, 0, 0, w, "A")
        if one.y <= 0 then return nil end
        return math.max(1, math.floor(all.y / one.y + 0.5))
    end)
    if ok and lines then return lines end
    return math.max(1, math.ceil(Graphics.freetype.easy_measureWidth(font, tostring(value)) / math.max(1, w)))
end


-- The height of one wrapped line in a font, as FTL spaces them (Multiverse's fonts are taller than the base game's).
function ui.lineHeight(font, fallback)
    local ok, one = pcall(function()
        return Graphics.freetype.easy_measurePrintLines(ui.font(font, "A"), 0, 0, 999, "A").y
    end)
    if ok and tonumber(one) and one > 0 then return math.floor(one + 0.5) end
    return fallback or 14
end

-- FTL's outlined title fonts, the ones of JUMP, HULL or the store tabs: 62 for buttons, 63 bigger, 61 half
-- the size of 62.
ui.FONT_BUTTON, ui.FONT_BUTTON_BIG, ui.FONT_BUTTON_SMALL = 62, 63, 61
-- How far below the y it is given each one prints its letters, measured in game.
ui.FONT_BUTTON_DROP = { [61] = 2, [62] = 4, [63] = 4 }

-- Capitals as FTL writes its buttons, accented letters included (string.upper only knows ASCII).
local UPPER = {
    ["à"] = "À", ["â"] = "Â", ["ä"] = "Ä", ["á"] = "Á", ["ã"] = "Ã", ["ç"] = "Ç", ["é"] = "É", ["è"] = "È",
    ["ê"] = "Ê", ["ë"] = "Ë", ["í"] = "Í", ["î"] = "Î", ["ï"] = "Ï", ["ñ"] = "Ñ", ["ó"] = "Ó", ["ô"] = "Ô",
    ["ö"] = "Ö", ["õ"] = "Õ", ["ú"] = "Ú", ["ù"] = "Ù", ["û"] = "Û", ["ü"] = "Ü",
}
-- Only a-z through string.upper: under a Windows code page locale it also changes the bytes of UTF-8 letters
-- (0x9C, the second byte of Ü, is œ in cp1252 and became Œ).
function ui.upper(value)
    return (tostring(value):gsub("[a-z]", string.upper):gsub("[\195][\128-\191]", UPPER))
end

-- The big title fonts do not shrink on their own: pick the largest one the text fits in.
function ui.fittingFont(sizes, maxWidth, value)
    for _, size in ipairs(sizes) do
        if ui.width(size, value) <= maxWidth then
            return size
        end
    end
    return sizes[#sizes]
end

-- FTL does not always shrink a text to fit, so a text too wide for its font is cut with an ellipsis.
local function fit(font, value, maxWidth)
    if ui.width(font, value) <= maxWidth then
        return value
    end
    local cut = value
    while #cut > 1 and ui.width(font, cut .. "...") > maxWidth do
        local last = utf8 and utf8.offset(cut, -1) or #cut
        cut = cut:sub(1, (last or #cut) - 1)
    end
    return cut .. "..."
end

function ui.text(font, x, y, maxWidth, tone, value, alpha)
    maxWidth = math.max(8, maxWidth)
    Graphics.CSurface.GL_SetColor(ui.color(tone, alpha))
    value = fit(font, ui.glyphs(font, value), maxWidth)
    Graphics.freetype.easy_printAutoShrink(ui.font(font, value), x, y, maxWidth, false, value)
end

function ui.textRight(font, right, y, maxWidth, tone, value, alpha)
    local w = math.min(ui.width(font, value), maxWidth)
    ui.text(font, right - w, y, w, tone, value, alpha)
end

function ui.textCenter(font, center, y, maxWidth, tone, value, alpha)
    local w = math.min(ui.width(font, value), maxWidth)
    ui.text(font, math.floor(center - w / 2), y, w, tone, value, alpha)
end

-- Splits a text at its spaces into at most maxLines lines of maxWidth; only the last one may be cut.
function ui.lines(font, value, maxWidth, maxLines)
    local lines, current = {}, nil
    for word in tostring(value):gmatch("%S+") do
        local candidate = current and (current .. " " .. word) or word
        if current ~= nil and ui.width(font, candidate) > maxWidth and #lines < maxLines - 1 then
            lines[#lines + 1] = current
            current = word
        else
            current = candidate
        end
    end
    lines[#lines + 1] = current or ""
    return lines
end

-- A short label on one line, or on two when it does not fit: y is where a single line would sit.
local function twoLines(draw, font, at, y, maxWidth, lineH, tone, value, alpha)
    local lines = ui.width(font, value) <= maxWidth and { tostring(value) } or ui.lines(font, value, maxWidth, 2)
    local top = y - math.floor((#lines - 1) * lineH / 2)
    for index, line in ipairs(lines) do
        draw(font, at, top + (index - 1) * lineH, maxWidth, tone, line, alpha)
    end
end

function ui.textTwoLines(...) twoLines(ui.text, ...) end
function ui.textCenterTwoLines(...) twoLines(ui.textCenter, ...) end

function ui.wrapped(font, x, y, maxWidth, tone, value, alpha)
    Graphics.CSurface.GL_SetColor(ui.color(tone, alpha))
    value = ui.glyphs(font, value)
    Graphics.freetype.easy_printAutoNewlines(ui.font(font, value), x, y, math.max(8, maxWidth), value)
end

function ui.bar(x, y, w, h, ratio, tone)
    ui.rect(x, y, w, h, "faint")
    local filled = math.floor(w * math.max(0, math.min(1, ratio or 0)))
    if filled > 0 then
        ui.rect(x, y, filled, h, tone or "border")
    end
end

function ui.inside(area, x, y)
    return area ~= nil and x >= area.x and x <= area.x + area.w and y >= area.y and y <= area.y + area.h
end

function ui.mouse()
    if _G.apMousePosition then
        return apMousePosition(-1, -1)
    end
    return -1, -1
end

function ui.hovered(area)
    local mx, my = ui.mouse()
    return ui.inside(area, mx, my)
end

-- style: "primary" (filled), "secondary" (outlined) or "danger".
function ui.button(area, label, style, disabled)
    local over = not disabled and ui.hovered(area)
    if style == "primary" then
        ui.rect(area.x, area.y, area.w, area.h, over and "border" or "accent")
        ui.textCenter(10, area.x + area.w / 2, area.y + math.floor((area.h - 12) / 2), area.w - 12,
            disabled and "dim" or "text", label)
        return
    end
    ui.rect(area.x, area.y, area.w, area.h, over and "hover" or "card")
    ui.outline(area.x, area.y, area.w, area.h, style == "danger" and "warn" or (disabled and "faint" or "accent"), 1)
    ui.textCenter(10, area.x + area.w / 2, area.y + math.floor((area.h - 12) / 2), area.w - 12,
        disabled and "dim" or (style == "danger" and "warn" or "title"), label)
end

function ui.checkbox(x, y, checked, label, maxWidth)
    ui.outline(x, y + 1, 12, 12, checked and "good" or "dim", 1)
    if checked then
        ui.rect(x + 3, y + 4, 6, 6, "good")
    end
    ui.text(9, x + 20, y, maxWidth - 20, checked and "text" or "dim", label)
end

function ui.shade()
    ui.rect(0, 0, 1280, 720, "shade")
end

-- Under a full-screen panel the mouse still hovers the ship: FTL's own tooltip must not draw over the panel.
function ui.hideGameTooltip()
    pcall(function()
        local mouse = Hyperspace.Mouse
        mouse.tooltip = ""
        mouse.tooltipTimer = 0
    end)
end

function ui.window(x, y, w, h, accent)
    ui.rect(x, y, w, h, "window")
    ui.outline(x, y, w, h, accent or "border", 2)
end

-- The game's own pictures. Each is looked up once; a missing one is remembered as false, not retried every frame.
local images = {}
-- A file the game lacks comes back as its shared "missing" picture, a yellow warning triangle, not as nothing.
local missing = nil
local function missingPicture()
    if missing == nil then
        local ok, texture = pcall(function() return Hyperspace.Resources:GetImageId("archipelago/no_such_image.png") end)
        missing = ok and texture or false
    end
    return missing or nil
end

function ui.image(path)
    if path == nil then return nil end
    if images[path] == nil then
        local ok, texture = pcall(function() return Hyperspace.Resources:GetImageId(path) end)
        local found = ok and texture and (texture.width or 0) > 0 and texture ~= missingPicture()
        images[path] = found and texture or false
    end
    return images[path] or nil
end

-- Draws part of a texture (u and v from 0 to 1) in a box.
-- color, when given, tints it (a white picture takes that colour).
function ui.blit(texture, x, y, w, h, alpha, u1, u2, v1, v2, color)
    Graphics.CSurface.GL_BlitImagePartial(texture, x, y, w, h, u1 or 0, u2 or 1, v1 or 0, v2 or 1,
        alpha or 1, color or Graphics.GL_Color(1, 1, 1, 1), false)
end

-- A picture stretched to any width that keeps its cap pixels on each side as drawn (a slanted tab, a button).
function ui.blitStretched(texture, x, y, w, h, cap, alpha)
    local tw = texture.width or 1
    cap = math.min(cap, math.floor(w / 2))
    local u = cap / tw
    ui.blit(texture, x, y, cap, h, alpha, 0, u)
    ui.blit(texture, x + cap, y, w - cap * 2, h, alpha, u, 1 - u)
    ui.blit(texture, x + w - cap, y, cap, h, alpha, 1 - u, 1)
end

-- A picture stretched to any box that keeps its cap pixels on each edge as drawn (a panel with cut corners).
function ui.blitNine(texture, x, y, w, h, cap, alpha, color)
    local tw, th = texture.width or 1, texture.height or 1
    local cx, cy = math.min(cap, math.floor(w / 2)), math.min(cap, math.floor(h / 2))
    local us, vs = { 0, cap / tw, 1 - cap / tw, 1 }, { 0, cap / th, 1 - cap / th, 1 }
    local xs, ws = { x, x + cx, x + w - cx }, { cx, w - cx * 2, cx }
    local ys, hs = { y, y + cy, y + h - cy }, { cy, h - cy * 2, cy }
    for row = 1, 3 do
        for col = 1, 3 do
            if ws[col] > 0 and hs[row] > 0 then
                ui.blit(texture, xs[col], ys[row], ws[col], hs[row], alpha, us[col], us[col + 1], vs[row], vs[row + 1],
                    color)
            end
        end
    end
end

-- Part of a picture (sx, sy, sw, sh in its pixels) drawn in a box, mirrored when flipX or flipY.
function ui.blitPart(texture, sx, sy, sw, sh, x, y, w, h, flipX, flipY, alpha)
    local tw, th = texture.width or 1, texture.height or 1
    local u1, u2, v1, v2 = sx / tw, (sx + sw) / tw, sy / th, (sy + sh) / th
    if flipX then u1, u2 = u2, u1 end
    if flipY then v1, v2 = v2, v1 end
    ui.blit(texture, x, y, w, h, alpha, u1, u2, v1, v2)
end

-- A box filled with copies of part of a picture side by side, so a pattern keeps its pixels.
function ui.tilePart(texture, sx, sy, sw, sh, x, y, w, h, flipX, flipY, alpha)
    local dy = 0
    while dy < h do
        local ph = math.min(sh, h - dy)
        local dx = 0
        while dx < w do
            local pw = math.min(sw, w - dx)
            ui.blitPart(texture, sx, sy, pw, ph, x + dx, y + dy, pw, ph, flipX, flipY, alpha)
            dx = dx + pw
        end
        dy = dy + ph
    end
end

-- A framed box cut from part of a picture (src = { x, y, w, h }): its corners kept as drawn, its edges and its
-- middle tiled, so a patterned inside keeps its pixels. caps = { left, top, right, bottom } in pixels; a box
-- smaller than the caps takes each corner's outer part. opts:
--   flipTop: the top edge is the bottom one turned over (the picture has a header on top);
--   mirrorRight: the right edge is the left one mirrored (the picture has something else on its right);
--   centre: the part of the picture tiled in the middle, chosen so its pattern repeats;
--   run: the columns (x, w) and rows (y, h) tiled along the edges, the centre's when not given.
function ui.slice(texture, src, caps, x, y, w, h, opts)
    opts = opts or {}
    local flipTop = opts.flipTop == true
    local sl, sr, sb = caps[1], caps[3], caps[4]
    local st = flipTop and sb or caps[2]
    local l, r = math.min(sl, math.floor(w / 2)), math.min(sr, math.floor(w / 2))
    local t, b = math.min(st, math.floor(h / 2)), math.min(sb, math.floor(h / 2))
    local mw, mh = w - l - r, h - t - b
    local c = opts.centre or { x = src.x + sl, y = src.y + st, w = src.w - sl - sr, h = src.h - st - sb }
    local run = opts.run or c
    local topY = flipTop and (src.y + src.h - t) or src.y
    local bottomY = src.y + src.h - b
    local rx, rflip = src.x + src.w - r, false
    if opts.mirrorRight then rx, rflip = src.x, true end
    local part, tile = ui.blitPart, ui.tilePart
    part(texture, src.x, topY, l, t, x, y, l, t, false, flipTop)
    part(texture, rx, topY, r, t, x + w - r, y, r, t, rflip, flipTop)
    part(texture, src.x, bottomY, l, b, x, y + h - b, l, b, false, false)
    part(texture, rx, bottomY, r, b, x + w - r, y + h - b, r, b, rflip, false)
    if mw > 0 then
        tile(texture, run.x, topY, run.w, t, x + l, y, mw, t, false, flipTop)
        tile(texture, run.x, bottomY, run.w, b, x + l, y + h - b, mw, b, false, false)
    end
    if mh > 0 then
        tile(texture, src.x, run.y, l, run.h, x, y + t, l, mh, false, false)
        tile(texture, rx, run.y, r, run.h, x + w - r, y + t, r, mh, rflip, false)
        if mw > 0 then tile(texture, c.x, c.y, c.w, c.h, x + l, y + t, mw, mh, false, false) end
    end
end

-- FTL's windows, cut from its own pictures so every Archipelago window looks like the game it runs in
-- (Multiverse replaces them with its blue ones). A picture of another size (a mod that redraws it) is not cut:
-- the window is drawn flat instead.
local GAME_PICTURES = {
    options = { "optionsUI_new.png", 826, 450 },
    escape = { "optionsUI/escape_main.png", 162, 295 },
}

function ui.gamePicture(name)
    local wanted = GAME_PICTURES[name]
    local texture = ui.image(wanted[1])
    if texture and texture.width == wanted[2] and texture.height == wanted[3] then return texture end
    return nil
end

-- The light frame of the Options window around a box (x, y, w, h: its outside, glow included), its edges and
-- corners taken from optionsUI_new.png and its body filled with the frame's own colour. Drawn flat without it.
function ui.gameWindow(x, y, w, h)
    local pic = ui.gamePicture("options")
    if not pic then
        ui.rect(x + 10, y + 10, w - 20, h - 20, "window")
        ui.outline(x + 10, y + 10, w - 20, h - 20, "border", 2)
        return false
    end
    local part = ui.blitPart
    local right, bottom = x + w - 36, y + h - 26
    part(pic, 100, 30, 1, 1, x + 14, y + 16, w - 28, h - 42)
    part(pic, 790, 35, 36, 26, x, y, 36, 26, true, false)
    part(pic, 300, 35, 100, 26, x + 36, y, w - 72, 26)
    part(pic, 790, 35, 36, 26, right, y, 36, 26)
    part(pic, 0, 100, 14, 10, x, y + 26, 14, h - 52)
    part(pic, 812, 100, 14, 10, x + w - 14, y + 26, 14, h - 52)
    part(pic, 790, 35, 36, 26, right, bottom, 36, 26, false, true)
    part(pic, 790, 35, 36, 26, x, bottom, 36, 26, true, true)
    part(pic, 300, 35, 100, 26, x + 36, bottom, w - 72, 26, false, true)
    return true
end

-- A window's title, in dark ink on its light frame: the game's button font when it fits, a plain one if not.
-- A window's light rim is as wide on every side: its well stands 20 pixels in from the outside (10 of glow,
-- 10 of rim), under the title band when there is one.
ui.GAME_RIM = 20
function ui.gameWellOf(box, header)
    local top = header or ui.GAME_RIM
    return { x = box.x + ui.GAME_RIM, y = box.y + top, w = box.w - ui.GAME_RIM * 2,
             h = box.h - top - ui.GAME_RIM }
end

function ui.gameHeader(box, value)
    local word = ui.upper(value)
    local room = box.w - 40
    if ui.width(ui.FONT_BUTTON, word) <= room then
        ui.text(ui.FONT_BUTTON, box.x + 20, box.y + 13, room, "ink", word)
    else
        ui.text(12, box.x + 20, box.y + 16, room, "ink", word)
    end
end

-- A dark well in a window: the slot of the pause menu's buttons (escape_main.png) stretched to the box.
function ui.gameWell(x, y, w, h)
    local pic = ui.gamePicture("escape")
    if pic then
        ui.slice(pic, { x = 13, y = 14, w = 136, h = 32 }, { 8, 8, 8, 8 }, x, y, w, h,
            { centre = { x = 21, y = 22, w = 120, h = 15 } })
    else
        ui.rect(x, y, w, h, "card")
    end
end

-- A brown panel of the Options window (the band behind its sliders), stretched to the box: the label band of a
-- window, like the hangar's "Current Ship Achievements". Multiverse's picture gives its own colour.
function ui.gamePanel(x, y, w, h)
    local pic = ui.gamePicture("options")
    if pic then
        ui.slice(pic, { x = 422, y = 73, w = 386, h = 214 }, { 10, 10, 10, 10 }, x, y, w, h,
            { centre = { x = 440, y = 90, w = 40, h = 40 } })
    else
        ui.rect(x, y, w, h, "card")
    end
end

-- The same slot 4 pixels around a button or a line, as the pause menu lays its buttons.
local slotted = nil
-- onLight: the slot stands on a window's light rim, where the button's light corners can't be seen.
local maskCorners
function ui.gameSlot(area, onLight)
    ui.gameWell(area.x - 4, area.y - 4, area.w + 8, area.h + 8)
    slotted = (not onLight) and { x = area.x, y = area.y, w = area.w, h = area.h } or nil
    -- The slot's picture has the light frame of the pause menu beyond its cut corners: on a dark well those
    -- four light triangles would show.
    if not onLight then maskCorners(area) end
end

-- FTL's button fills its whole box, 4 pixels around the area given, corners included: on a light frame that
-- can't be seen, in a slot on a dark well it leaves four small light triangles. They are painted over with the slot's
-- own dark, read from the same picture so Multiverse's blue matches.
local CORNER = 6
-- paint(x, y, w, h) redraws what lies under the button there.
function ui.buttonCorners(area, paint)
    local left, top = area.x - 4, area.y - 4
    local right, bottom = area.x + area.w + 4, area.y + area.h + 4
    for row = 0, CORNER - 1 do
        local w = CORNER - row
        paint(left, top + row, w, 1)
        paint(right - w, top + row, w, 1)
        paint(left, bottom - 1 - row, w, 1)
        paint(right - w, bottom - 1 - row, w, 1)
    end
end

maskCorners = function(area)
    local pic = ui.gamePicture("escape")
    local function paint(x, y, w, h)
        if pic then
            ui.blitPart(pic, 21, 22, 1, 1, x, y, w, h)
        else
            ui.rect(x, y, w, h, "card")
        end
    end
    ui.buttonCorners(area, paint)
    -- The slot's right side comes from the picture's right edge, one pixel further out: its chamfer leaves a
    -- light diagonal just beyond the triangles above (seen on Windows and Linux alike).
    local right, top, bottom = area.x + area.w + 4, area.y - 4, area.y + area.h + 4
    for row = 0, CORNER do
        paint(right - (CORNER + 1 - row), top + row, 1, 1)
        paint(right - (CORNER + 1 - row), bottom - 1 - row, 1, 1)
    end
end

-- A tick box drawn in the colours of FTL's top bar buttons: light rim, dark inside, yellow when ticked or under
-- the mouse.
ui.COLOR.game_light = { 0.92, 0.96, 0.90, 1.0 }
ui.COLOR.game_ink = { 0.21, 0.29, 0.35, 1.0 }
ui.COLOR.game_yellow = { 1.0, 0.90, 0.37, 1.0 }
ui.COLOR.ink = ui.COLOR.ink or { 0.11, 0.11, 0.11, 1.0 }
function ui.gameCheckbox(x, y, checked, label, maxWidth, over)
    ui.rect(x, y, 14, 14, over and "game_yellow" or "game_light")
    ui.rect(x + 2, y + 2, 10, 10, "faint")
    if checked then
        ui.rect(x + 4, y + 4, 6, 6, "game_yellow")
    end
    ui.text(9, x + 22, y + 1, maxWidth - 22, checked and "text" or "dim", label)
end

-- FTL's own button, as its menus draw it: hover, selected (yellow) and greyed out come from the game, and so do
-- Multiverse's colours. One button is kept for each key and rebuilt when its place or text changes.
-- Without the game's buttons (an old Hyperspace, the tests' simulator), a plain button is drawn instead.
local gameButtons = {}
function ui.gameButton(key, area, label, selected, disabled, font)
    font = font or ui.FONT_BUTTON
    local word = ui.upper(label)
    local kept = gameButtons[key]
    if kept == nil or kept.word ~= word or kept.font ~= font or kept.x ~= area.x or kept.y ~= area.y
        or kept.w ~= area.w or kept.h ~= area.h then
        local ok, button = pcall(function()
            local made = Hyperspace.TextButton()
            made:OnInit(Hyperspace.Point(area.x, area.y), Hyperspace.Point(area.w, area.h), 4,
                Hyperspace.TextString(word, true), font)
            return made
        end)
        kept = { word = word, font = font, x = area.x, y = area.y, w = area.w, h = area.h, button = ok and button or false }
        gameButtons[key] = kept
    end
    local button = kept.button
    local drawn = button and pcall(function()
        local mx, my = ui.mouse()
        button.bActive = not disabled
        button.bSelected = selected == true
        button:MouseMove(mx, my, false)
        button:OnRender()
    end)
    local inSlot = slotted ~= nil and slotted.x == area.x and slotted.y == area.y and slotted.w == area.w
        and slotted.h == area.h
    slotted = nil
    if drawn and inSlot then maskCorners(area) end
    if not drawn then
        ui.rect(area.x, area.y, area.w, area.h, selected and "warn" or (ui.hovered(area) and not disabled and "hover" or "card"))
        ui.outline(area.x, area.y, area.w, area.h, "border", 1)
        ui.textCenter(10, area.x + area.w / 2, area.y + math.floor((area.h - 12) / 2), area.w - 12,
            disabled and "dim" or "text", word)
    end
    return drawn == true
end

-- A button of FTL's home screen (CONTINUE, NEW GAME...): its word alone in the outlined title font, light, yellow
-- under the mouse, grey when it can't be used. The big font when the word fits the area, the button font if not.
-- align: "left" (default), "right" or "center". Returns the width drawn.
ui.MENU_BUTTON_H = 26
function ui.menuButton(area, label, disabled, align, font)
    local word = ui.upper(label)
    font = font or (ui.width(ui.FONT_BUTTON_BIG, word) <= area.w and ui.FONT_BUTTON_BIG or ui.FONT_BUTTON)
    local w = math.min(ui.width(font, word), area.w)
    local x = area.x
    if align == "right" then x = area.x + area.w - w elseif align == "center" then x = math.floor(area.x + (area.w - w) / 2) end
    local tone = disabled and "dim" or (ui.hovered(area) and "game_yellow" or "game_light")
    -- The title fonts draw about 4 pixels below the y given.
    local textH = font == ui.FONT_BUTTON_BIG and 24 or 18
    ui.text(font, x, area.y + math.floor((area.h - textH) / 2) - 4, w, tone, word)
    return w
end

-- Whether a row of home screen buttons holds its words whole, 16 pixels apart.
function ui.menuRowFits(labels, w)
    local total = 0
    for _, label in ipairs(labels) do total = total + ui.width(ui.FONT_BUTTON, ui.upper(label)) end
    return total + 16 * (#labels - 1) <= w
end

-- A row of home screen buttons across a width: all in the button font, the first
-- word on the left, the last on the right, the others spread evenly between. Returns the font and one area per
-- word, in order.
function ui.menuRow(labels, x, y, w, h)
    local function lay(font)
        local widths, total = {}, 0
        for index, label in ipairs(labels) do
            widths[index] = ui.width(font, ui.upper(label))
            total = total + widths[index]
        end
        return widths, total
    end
    local minGap = 16
    local font = ui.FONT_BUTTON
    local widths, total = lay(font)
    -- Still too wide (a long translation): each word gets an equal share and shrinks into it.
    if total + minGap * (#labels - 1) > w then
        local share = math.floor((w - minGap * (#labels - 1)) / #labels)
        for index = 1, #labels do widths[index] = math.min(widths[index], share) end
        total = 0
        for index = 1, #labels do total = total + widths[index] end
    end
    local gap = #labels > 1 and math.floor((w - total) / (#labels - 1)) or 0
    local areas, at = {}, x
    for index = 1, #labels do
        if index == #labels and #labels > 1 then at = x + w - widths[index] end
        areas[index] = { x = at, y = y, w = widths[index], h = h }
        at = at + widths[index] + gap
    end
    return font, areas
end

-- A race as the ship shows it: the first frame of its sprite sheet, facing down. Works for Multiverse races too.
local CREW_FRAME = 35
function ui.raceSprite(race, x, y, size, alpha)
    race = (_G.apRaceNames or {})[race] or race
    local texture = race and ui.image("people/" .. tostring(race) .. "_base.png")
    if texture == nil or (texture.width or 0) < CREW_FRAME then return false end
    ui.blit(texture, x, y, size, size, alpha, 0, CREW_FRAME / texture.width, 0, CREW_FRAME / texture.height)
    return true
end

-- A weapon lying flat, as stores show it: the first frame of its art, turned a quarter, centred in the box.
-- Lua cannot load a weapon animation, so the frame comes from the game data (and Multiverse's).
local function weaponFrame(blueprint)
    local art = (((_G.apGameData or {}).weaponArt) or {})[tostring(blueprint)]
    local texture = art and ui.image(art[1])
    if texture == nil or not texture then return nil end
    local w, h, fw, fh, column, row = art[2], art[3], art[4], art[5], art[6] or 0, art[7] or 0
    -- Rows count from the bottom of the sheet.
    local top = (math.floor(h / fh) - 1 - row) * fh
    return { texture = texture, w = fw, h = fh, u = column * fw / w, v = top / h, du = fw / w, dv = fh / h }
end

function ui.weaponArt(blueprint, x, y, w, h, alpha)
    local frame = weaponFrame(blueprint)
    if frame == nil then return false end
    -- Turned, the frame's height lies across the box: shrink only when it would not fit.
    local scale = math.min(1, w / frame.h, h / frame.w)
    local fw, fh = frame.w * scale, frame.h * scale
    Graphics.CSurface.GL_PushMatrix()
    -- A quarter turn clockwise: the barrel points right, as in a store.
    Graphics.CSurface.GL_Translate(x + (w + fh) / 2, y + (h - fw) / 2, 0)
    Graphics.CSurface.GL_Rotate(90, 0, 0, 1)
    ui.blit(frame.texture, 0, 0, fw, fh, alpha, frame.u, frame.u + frame.du, frame.v, frame.v + frame.dv)
    Graphics.CSurface.GL_PopMatrix()
    return true
end

-- A ship layout as the ship list shows it (its "miniship" picture), fitted in the box.
function ui.shipMini(layout, x, y, w, h, alpha)
    local ok, file = pcall(function()
        return Hyperspace.Global.GetInstance():GetBlueprints():GetShipBlueprint(layout, -1).imgFile
    end)
    local texture = ok and file and ui.image("customizeUI/miniship_" .. tostring(file) .. ".png")
    if texture == nil or not texture then return false end
    local scale = math.min(w / texture.width, h / texture.height)
    local mw, mh = texture.width * scale, texture.height * scale
    ui.blit(texture, x + (w - mw) / 2, y + (h - mh) / 2, mw, mh, alpha)
    return true
end

-- A drone as the game draws it: the drone itself at its own size, a crew drone's sprite like a crew member,
-- or its drone bar icon doubled (pixel art stays sharp at twice its size). The path comes from the game data.
function ui.droneArt(blueprint, x, y, w, h, alpha)
    -- The game data first, then the drone the game itself would draw (a mod may have moved the file).
    local path = (((_G.apGameData or {}).droneArt) or {})[tostring(blueprint)]
    local texture = path and ui.image(path)
    if not texture then
        local ok, name = pcall(function() return Hyperspace.Blueprints:GetDroneBlueprint(blueprint).droneImage end)
        path = ok and name and ("ship/drones/" .. tostring(name) .. "_base.png") or nil
        texture = path and ui.image(path)
    end
    if texture == nil or not texture then return false end
    if path:sub(1, 7) == "people/" then
        local size = math.min(h, 70)
        ui.blit(texture, x + (w - size) / 2, y + (h - size) / 2, size, size, alpha,
            0, CREW_FRAME / texture.width, 0, CREW_FRAME / texture.height)
        return true
    end
    local scale = path:sub(1, 9) == "systemUI/" and 2 or 1
    scale = math.min(scale, w / texture.width, h / texture.height * 2)
    local dw, dh = texture.width * scale, texture.height * scale
    ui.blit(texture, x + (w - dw) / 2, y + (h - dh) / 2, dw, dh, alpha)
    return true
end

-- A system's green icon from the game (64 pixels with a wide margin), drawn at its own size.
function ui.systemIcon(id, x, y, w, h, alpha)
    local texture = ui.image("icons/s_" .. tostring(id) .. "_green1.png")
    if texture == nil or not texture then return false end
    local size = math.min(64, w, h * 1.5)
    ui.blit(texture, x + (w - size) / 2, y + (h - size) / 2, size, size, alpha)
    return true
end

_G.apUi = ui
