-- Auto Save: periodic progress writes through Game:writeSave().
return function(mod)
  local state = {
    elapsed = 0,
    notifyRemaining = 0,
    saving = false,
  }

  local NOTIFY_TEXT = "Game saved."
  local NOTIFY_DURATION = 2.5
  local BOX_TILES_W = 20
  local BOX_TILES_H = 3

  mod.options:define({
    {
      key = "enabled",
      type = "toggle",
      label = "AUTO SAVE",
      default = true,
      help = "Save progress automatically while you play.",
    },
    {
      key = "interval",
      type = "choice",
      label = "INTERVAL",
      default = 300,
      choices = {
        { "OFF", 0 },
        { "1 MIN", 60 },
        { "2 MIN", 120 },
        { "5 MIN", 300 },
        { "10 MIN", 600 },
        { "15 MIN", 900 },
        { "30 MIN", 1800 },
      },
      help = "How often to save on the map (idle overworld only).",
    },
    {
      key = "notify",
      type = "toggle",
      label = "MESSAGE",
      default = true,
      help = "Show a text box after each autosave (closes by itself).",
    },
  })

  local function intervalSeconds()
    if not mod.options:get("enabled") then return 0 end
    local value = mod.options:get("interval")
    if type(value) ~= "number" then return 0 end
    return value
  end

  local function overworldIdle(game)
    local ow = game and game.overworld
    if not (ow and ow.player) then return false end
    if game.stack and game.stack:top() ~= ow then return false end
    if ow.player.moving then return false end
    if ow.runner and ow.runner.isRunning and ow.runner:isRunning() then return false end
    if #(ow.scriptMoves or {}) > 0 then return false end
    if ow.engaging or ow.emote or ow.teleportOut or ow.transitioning then
      return false
    end
    return true
  end

  local function showNotify()
    if mod.options:get("notify") then
      state.notifyRemaining = NOTIFY_DURATION
    end
  end

  -- Vanilla-style text box at the bottom of the playfield; no A press.
  local function drawNotify(viewport)
    if state.notifyRemaining <= 0 then return end
    local g = love and love.graphics
    if not (g and viewport and mod.ui and mod.ui.Font) then return end

    local gx = viewport.gameX or 0
    local gy = viewport.gameY or 0
    local gw = viewport.gameWidth or 0
    local gh = viewport.gameHeight or 0
    if gw <= 0 or gh <= 0 then return end

    local scale = viewport.scale or (gw / (BOX_TILES_W * 8))
    local panelW = BOX_TILES_W * 8
    local panelH = BOX_TILES_H * 8
    local textW = #NOTIFY_TEXT * 8
    local textX = math.floor((panelW - textW) / 2)

    local x = gx + math.floor((gw - panelW * scale) / 2)
    local y = gy + gh - math.floor(panelH * scale)

    g.push("all")
    g.translate(x, y)
    g.scale(scale, scale)
    mod.ui.Font.drawBox(0, 0, BOX_TILES_W, BOX_TILES_H)
    g.setColor(0, 0, 0, 1)
    mod.ui.Font.draw(NOTIFY_TEXT, textX, 8)
    g.pop()
  end

  local function trySave(game)
    if state.saving or not game or not game.writeSave then return end
    if intervalSeconds() <= 0 or not overworldIdle(game) then return end

    state.saving = true
    local ok, result = pcall(game.writeSave, game)
    state.saving = false

    if ok and result ~= false then
      state.elapsed = 0
      mod.log:info("autosave OK")
      showNotify()
    elseif not ok then
      mod.log:warn("autosave failed: %s", tostring(result))
    end
  end

  mod.events:on("save.writing", function()
    state.elapsed = 0
  end)

  mod.events:on("save.loaded", function()
    state.elapsed = 0
    state.notifyRemaining = 0
  end)

  mod.events:on("save.created", function()
    state.elapsed = 0
    state.notifyRemaining = 0
  end)

  mod.events:on("mod.options_changed", function(ev)
    if ev and ev.mod == mod and (ev.key == "enabled" or ev.key == "interval") then
      state.elapsed = 0
    end
  end)

  mod.hooks:wrap("core.update", function(nextFn, game, dt)
    nextFn(game, dt)

    if state.notifyRemaining > 0 then
      state.notifyRemaining = state.notifyRemaining - dt
    end

    local interval = intervalSeconds()
    if interval <= 0 then return end

    if overworldIdle(game) then
      state.elapsed = state.elapsed + dt
      if state.elapsed >= interval then
        trySave(game)
      end
    end
  end)

  mod.hooks:wrap("render.hud", function(nextFn, game, viewport)
    nextFn(game, viewport)
    drawNotify(viewport)
  end)
end
