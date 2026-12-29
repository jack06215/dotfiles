local fvm_cache = vim.fs.normalize(vim.env.FVM_CACHE_PATH or "~/fvm")
local pub_cache = vim.fs.normalize(
  vim.env.PUB_CACHE or (vim.fn.has("win32") == 1 and vim.env.LOCALAPPDATA .. "/Pub/Cache" or "~/.pub-cache")
)

-- The Flutter version that the project pins, or nil. This reads .fvmrc and not
-- the .fvm/flutter_sdk link, because git ignores the link: a new worktree has
-- no link until someone runs `fvm install` there.
local function pinned_version(dir)
  local root = vim.fs.root(dir, ".fvmrc")
  if not root then
    return nil
  end
  local ok, fvmrc = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(root .. "/.fvmrc"), "\n"))
  end)
  return ok and type(fvmrc) == "table" and fvmrc.flutter or nil
end

-- The dart program for a project, or nil if it is not installed. The language
-- server is part of the SDK, and another version reports wrong errors, so a
-- project with a pin never falls back to the dart on PATH.
--
-- This does not run `fvm dart`: fvm can ask to install a missing SDK, and that
-- text on stdout breaks the LSP connection.
local function find_dart(dir)
  local version = pinned_version(dir)
  local program = version and vim.fs.joinpath(fvm_cache, "versions", version, "bin/cache/dart-sdk/bin/dart") or "dart"
  local dart = vim.fn.exepath(program)
  return dart ~= "" and dart or nil
end

local function is_dependency(fname)
  return vim.fs.relpath(pub_cache, fname) ~= nil or vim.fs.relpath(fvm_cache, fname) ~= nil
end

return {
  cmd = function(dispatchers, config)
    return vim.lsp.rpc.start(
      { find_dart(config.root_dir), "language-server", "--protocol=lsp" },
      dispatchers,
      { cwd = config.cmd_cwd }
    )
  end,
  root_dir = function(fname)
    -- "Go to definition" opens files of packages and of Flutter itself. They
    -- have their own pubspec.yaml, but only the server of the project that you
    -- came from knows how to resolve their imports.
    if is_dependency(fname) then
      local client = vim.lsp.get_clients({ name = "dartls" })[1]
      return client and client.config.root_dir
    end

    -- No root means that the server does not start, so a machine without the
    -- SDK gets no error on each Dart buffer.
    local root = vim.fs.root(fname, "pubspec.yaml")
    return root and find_dart(root) and root
  end,
}
