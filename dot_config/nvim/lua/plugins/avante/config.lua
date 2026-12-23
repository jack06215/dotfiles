-- avante.Config types the config after setup() merges in the defaults, so
-- LuaLS reports every field that opts leaves out. (partial) makes the inherited
-- fields optional and still checks their types. It does not apply to the class
-- of a nested table, so behaviour gets its own partial class. avante.Config
-- also types custom_tools as AvanteSlashCommand[], but avante calls
-- custom_tools when it is a function (lua/avante/llm_tools/init.lua).
---@class (partial) AvanteSetupOpts: avante.Config
---@field behaviour? AvanteSetupOpts.Behaviour
---@field custom_tools? AvanteLLMToolPublic[] | fun(): AvanteLLMToolPublic[]

---@class (partial) AvanteSetupOpts.Behaviour: avante.Config.Behaviour

return {
  {
    "yetone/avante.nvim", -- now avante-corp/avante.nvim; GitHub redirects
    -- A build function must run the build itself: lazy.nvim calls it and
    -- ignores what it returns, so returning "make" never builds anything.
    build = vim.fn.has("win32") == 1 and "powershell -ExecutionPolicy Bypass -File Build.ps1 -BuildFromSource false"
      -- macOS and Termux compile the libs with cargo in a lazy.nvim task,
      -- which runs in the background. `:AvanteBuild source=true` blocks nvim
      -- until cargo is done. macOS tracks main (see tag below), and no release
      -- has main's avante_llm lib. The release libs link glibc's libgcc_s and
      -- libstdc++, which Android does not have, so dlopen fails on Termux.
      --
      -- This is `make luajit`. On Termux it leaves out avante-html2md. Its
      -- html2md 0.2.17 dependency has an Android-only JNI module that does not
      -- compile with the jni 0.22 that it requires. Only avante's fetch tool
      -- uses the library, and that tool returns an error when it is missing.
      -- cargo names a macOS lib libavante_x.dylib, and nvim loads
      -- lua/avante_x.so, so the copy renames it. Each copy removes the old
      -- file first, as the Makefile does, because a write into a library that
      -- a running nvim has loaded can crash that nvim.
      --
      -- A function, not a shell string, because lazy.nvim kills every process
      -- that it starts after git.timeout (120 s by default), and cargo on a
      -- phone needs much longer. A killed build keeps the libraries of the
      -- previous avante version, and the Lua code of the new version rejects
      -- them ("Incompatible avante_acp native module"). Task:spawn is what
      -- lazy.nvim uses for a string build, and it accepts its own timeout. It
      -- is internal to lazy.nvim, so the assert stops the build with a clear
      -- error if a lazy.nvim update removes it.
      or (vim.fn.has("android") == 1 or vim.fn.has("mac") == 1)
        and function(plugin)
          local android = vim.fn.has("android") == 1
          local cmds = {
            "cargo build --release --no-default-features --features=luajit --workspace"
              .. (android and " --exclude avante-html2md" or ""),
            [[for f in target/release/libavante_*.]]
              .. (android and "so" or "dylib")
              .. [[; do n=${f##*/lib}; n=${n%.*}.so; rm -f "lua/$n" && cp "$f" "lua/$n" || exit; done]],
          }
          if android then
            table.insert(cmds, 2, "rm -f lua/avante_html2md.so")
          end
          local task = require("lazy.async").running()
          assert(task and task.spawn, "avante build: lazy.nvim no longer runs build functions in a task")
          local ok = task:spawn("sh", {
            args = { "-c", table.concat(cmds, " && ") },
            cwd = plugin.dir,
            -- One hour (in ms), sized past a full build from an empty target/.
            timeout = 60 * 60 * 1000,
          })
          -- Task:spawn reports a failed command only in the UI, not in a
          -- headless `Lazy! restore`, so raise the error for both.
          if not ok then
            error("avante build: cargo build or the copy into lua/ failed")
          end
        end
      -- Downloads the release libs. Not `make`, whatever upstream's README
      -- says: the Makefile only compiles from source, which needs cargo.
      -- `:AvanteBuild source=true` is that path.
      or ":AvanteBuild",
    event = "VeryLazy",
    version = false, -- Never set this value to "*"! Never!
    -- main loads a native avante_llm module that the v0.5.0 release libraries
    -- do not include, so :AvanteBuild cannot download it and every request
    -- fails with "Failed to load avante_llm native module". macOS compiles
    -- its libs, so it tracks main. On v0.5.0, an inline edit (:AvanteEdit)
    -- through an ACP provider such as claude-code deletes the selection;
    -- upstream fixed it in d8f04b9. Windows and Linux download release libs,
    -- and avante_llm is not known to compile on Termux, so they stay on
    -- v0.5.0. lazy.nvim ignores this tag on a fresh install and on
    -- `:Lazy restore`, which check out the lazy-lock.json commit. Remove the
    -- pin when a release after v0.5.0 ships avante_llm.
    tag = vim.fn.has("mac") == 0 and "v0.5.0" or nil,
    ---@module 'avante'
    ---@type AvanteSetupOpts
    opts = {
      mode = "agentic",
      provider = "claude-code",
      providers = {
        copilot = {
          model = "claude-opus-5.6",
          -- avante accepts this but does not send it for Claude models: v0.5.0
          -- removes it from models that are not GPT or o-series, and on main
          -- the rig library refuses every option on Copilot's chat route.
          -- Claude models then run at Copilot's default effort.
          extra_request_body = { reasoning_effort = "xhigh" },
        },
        ollama = {
          model = "qwen3.6:35b",
          extra_request_body = { options = { num_ctx = 20000 } },
          is_env_set = function()
            return require("avante.providers.ollama").check_endpoint_alive()
          end,
        },
      },
      acp_providers = {
        ["claude-code"] = {
          env = { CLAUDE_CODE_EXECUTABLE = vim.fn.exepath("claude") },
        },
      },
      -- Avante warns that Copilot as the suggestions provider floods the API
      -- (yetone/avante.nvim#1048).
      auto_suggestions_provider = nil,
      behaviour = {
        auto_suggestions = false,
        -- Default is false; true lets the agent read .env and other ignored files.
        allow_access_to_git_ignored_files = false,
        -- Default (true) runs bash and writes files without asking. Auto-approve
        -- read-only tools and confirm everything else.
        auto_approve_tool_permissions = { "view", "ls", "glob", "grep", "get_diagnostics" },
      },
      -- LazyVim ships snacks; the native selector is broken alongside blink.cmp.
      -- Our own snacks provider: avante's re-reads every matching file per key.
      selector = {
        provider = function(selector)
          require("plugins.avante.selector")(selector)
        end,
      },
      input = { provider = "snacks" },
      -- Avante's own tools stay on; mcphub's overlapping "neovim" server is off
      -- instead (nativeMCPServers.neovim.disabled in ~/.config/mcphub/servers.json).
      disabled_tools = {},
      -- MCP via mcphub.nvim (extensions.avante is already on in plugins/mcphub).
      -- Functions, so the prompt tracks running servers and mcphub loads first.
      system_prompt = function()
        local ok, mcphub = pcall(require, "mcphub")
        local hub = ok and mcphub.get_hub_instance()
        return hub and hub:get_active_servers_prompt() or ""
      end,
      custom_tools = function()
        local ok, ext = pcall(require, "mcphub.extensions.avante")
        return ok and { ext.mcp_tool() } or {}
      end,
    },
    dependencies = {
      "nvim-lua/plenary.nvim",
      "MunifTanjim/nui.nvim",
      { "ColinKennedy/mega.cmdparse", dependencies = { "ColinKennedy/mega.logging" } },
      "folke/snacks.nvim", -- selector + input
      {
        -- Support for image pasting
        "HakonHarnes/img-clip.nvim",
        event = "VeryLazy",
        opts = {
          default = {
            embed_image_as_base64 = false,
            prompt_for_file_name = false,
            drag_and_drop = {
              insert_mode = true,
            },
            use_absolute_path = true, -- Required for Windows users
          },
        },
      },
      {
        -- Markdown rendering support
        "MeanderingProgrammer/render-markdown.nvim",
        opts = {
          file_types = { "markdown", "Avante" },
        },
        ft = { "markdown", "Avante" },
      },
    },
  },
  {
    -- @file / @codebase mentions, /commands and #shortcuts in the Avante input
    "saghen/blink.cmp",
    optional = true,
    dependencies = { "Kaiser-Yang/blink-cmp-avante" },
    opts = {
      sources = {
        per_filetype = {
          AvanteInput = { inherit_defaults = true, "avante" },
        },
        providers = {
          avante = { module = "blink-cmp-avante", name = "Avante" },
        },
      },
    },
  },
}
