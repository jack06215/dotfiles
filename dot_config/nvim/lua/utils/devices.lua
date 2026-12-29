local M = {}

local function notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "Devices" })
end

---@param cmd string[]
---@param on_success fun(stdout: string)
---@param on_error? fun() Runs in place of the error message.
local function run(cmd, on_success, on_error)
  vim.system(
    cmd,
    { text = true },
    vim.schedule_wrap(function(result)
      if result.code == 0 then
        on_success(result.stdout)
      elseif on_error then
        on_error()
      else
        notify(table.concat(cmd, " ") .. " failed:\n" .. vim.trim(result.stderr), vim.log.levels.ERROR)
      end
    end)
  )
end

-- Not vim.system: its pipes close when Neovim quits, and the emulator must
-- outlive Neovim. So the output goes to a file, in a process of its own group.
---@param emulator string
---@param avd string
local function start_avd(emulator, avd)
  local log = vim.fn.tempname()
  local fd = assert(vim.uv.fs_open(log, "w", tonumber("644", 8)))
  local handle, err
  handle, err = vim.uv.spawn(
    emulator,
    { args = { "-avd", avd }, stdio = { nil, fd, fd }, detached = true },
    vim.schedule_wrap(function(code)
      handle:close()
      if code ~= 0 then
        local problems = vim.tbl_filter(function(line)
          return not line:match("^INFO")
        end, vim.fn.readfile(log, "", -5))
        notify(
          ("%s stopped with code %d. Its log is %s.\n%s"):format(avd, code, log, table.concat(problems, "\n")),
          vim.log.levels.ERROR
        )
      end
    end)
  )
  vim.uv.fs_close(fd)
  if not handle then
    notify("Cannot start " .. emulator .. ": " .. err, vim.log.levels.ERROR)
    return
  end
  handle:unref()
  notify("Starting " .. avd)
end

---The screen of an emulator in dp, which is the unit that Flutter lays out in.
---@param avd string
---@return { width: integer, height: integer }?
local function avd_screen(avd)
  local home = vim.env.ANDROID_AVD_HOME or vim.fs.normalize("~/.android/avd")
  local ok, lines = pcall(vim.fn.readfile, vim.fs.joinpath(home, avd .. ".avd", "config.ini"))
  local config = {}
  for _, line in ipairs(ok and lines or {}) do
    local key, value = line:match("^hw%.lcd%.(%w+)%s*=%s*(%d+)")
    if key then
      config[key] = tonumber(value)
    end
  end
  if not (config.width and config.height and config.density) then
    return nil
  end
  local function dp(pixels)
    return math.floor(pixels * 160 / config.density)
  end
  return { width = dp(config.width), height = dp(config.height) }
end

---Asks for an emulator, with the smallest screen first.
---@param avds string[]
---@param on_choice fun(avd: string)
local function select_avd(avds, on_choice)
  local items = vim.tbl_map(function(avd)
    local screen = avd_screen(avd)
    return { avd = avd, screen = screen, area = screen and screen.width * screen.height or math.huge }
  end, avds)
  table.sort(items, function(a, b)
    if a.area ~= b.area then
      return a.area < b.area
    end
    return a.avd < b.avd
  end)

  vim.ui.select(items, {
    prompt = "Android emulator",
    format_item = function(item)
      return item.screen and ("%s  %d x %d dp"):format(item.avd, item.screen.width, item.screen.height) or item.avd
    end,
  }, function(item)
    if item then
      on_choice(item.avd)
    end
  end)
end

---Starts an Android emulator. Asks which one only if there are several.
function M.launch_android()
  local emulator = vim.fn.exepath("emulator")
  if emulator == "" then
    notify("The Android emulator is not on PATH. On macOS, run setup_android_dev_tool.", vim.log.levels.WARN)
    return
  end

  run({ emulator, "-list-avds" }, function(stdout)
    -- Some versions of the emulator also print log lines here. The name of an
    -- AVD has no spaces.
    local avds = vim.tbl_filter(function(line)
      return line:match("^[%w._-]+$") ~= nil
    end, vim.split(stdout, "\r?\n"))

    if #avds == 0 then
      notify("There is no Android emulator. On macOS, run setup_android_dev_tool.", vim.log.levels.WARN)
    elseif #avds == 1 then
      start_avd(emulator, avds[1])
    else
      select_avd(avds, function(avd)
        start_avd(emulator, avd)
      end)
    end
  end)
end

-- Xcode 27 replaced Simulator.app with Device Hub, which shows one simulator
-- through this link. Apple does not document the link; Expo CLI uses it too.
-- An older Xcode has no app for the link, so `open` fails there.
---@param udid string
local function show_simulator(udid)
  run({ "open", "devices://device/open?id=" .. udid }, function() end, function()
    run({ "open", "-a", "Simulator" }, function() end)
  end)
end

---The iOS simulators: first those that run, then the last used.
---@param json string The output of `simctl list devices -j`.
local function parse_simulators(json)
  local simulators = {}
  for runtime, devices in pairs(vim.json.decode(json).devices) do
    local version = runtime:match("%.iOS%-([%d-]+)$")
    for _, device in ipairs(version and devices or {}) do
      table.insert(simulators, {
        name = device.name,
        udid = device.udid,
        version = version:gsub("-", "."),
        booted = device.state == "Booted",
        last_used = device.lastUsedAt or "",
      })
    end
  end
  table.sort(simulators, function(a, b)
    if a.booted ~= b.booted then
      return a.booted
    elseif a.last_used ~= b.last_used then
      return a.last_used > b.last_used
    elseif a.name ~= b.name then
      return a.name < b.name
    end
    return a.udid < b.udid
  end)
  return simulators
end

---Asks for an iOS simulator, starts it if necessary, and shows its window.
function M.launch_ios()
  run({ "xcrun", "simctl", "list", "devices", "available", "-j" }, function(stdout)
    local simulators = parse_simulators(stdout)
    if #simulators == 0 then
      notify("There is no iOS simulator. Run setup_ios_dev_tool.", vim.log.levels.WARN)
      return
    end

    vim.ui.select(simulators, {
      prompt = "iOS simulator",
      format_item = function(simulator)
        -- Two simulators can have the same name, so the start of the ID is in
        -- the label too.
        local label = ("%s  iOS %s  %s"):format(simulator.name, simulator.version, simulator.udid:sub(1, 8))
        return simulator.booted and label .. "  (running)" or label
      end,
    }, function(simulator)
      if not simulator then
        return
      elseif simulator.booted then
        show_simulator(simulator.udid)
        return
      end
      notify("Starting " .. simulator.name)
      run({ "xcrun", "simctl", "boot", simulator.udid }, function()
        show_simulator(simulator.udid)
      end)
    end)
  end)
end

return M
